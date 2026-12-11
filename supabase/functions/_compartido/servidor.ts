// Lo que comparten las Edge Functions de Squadra: llamadas a la base de datos,
// identificar a quien llama y enviar correos con Resend. Las claves secretas
// solo se leen aquí, del entorno del servidor; nunca llegan a la app.

import { plantillaCorreo, type TipoCorreo, webSquadra } from "./plantilla_correo.ts";
import { cargaToken } from "./segundo_paso.ts";

const URL_SUPABASE = Deno.env.get("SUPABASE_URL")!;
const CLAVE_SERVICIO = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const CLAVE_PUBLICA_ENTORNO = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(cuerpo: unknown, estado = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status: estado,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

export class ErrorBase extends Error {
  constructor(mensaje: string, readonly estado: number) {
    super(mensaje);
  }
}

export type Archivo = { bucket: string; ruta: string };

/// Borra archivos con la API de Storage (por SQL quedarían los bytes). Si
/// falla, lanza el error antes de tocar la base de datos: se puede reintentar.
export async function borrarArchivos(archivos: Archivo[], error: string) {
  const porBucket = Map.groupBy(archivos, (a) => a.bucket);
  for (const [bucket, lista] of porBucket) {
    const respuesta = await fetch(`${URL_SUPABASE}/storage/v1/object/${bucket}`, {
      method: "DELETE",
      headers: {
        apikey: CLAVE_SERVICIO,
        Authorization: `Bearer ${CLAVE_SERVICIO}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ prefixes: lista.map((a) => a.ruta) }),
    });
    if (!respuesta.ok) {
      console.error("Storage", respuesta.status, await respuesta.text());
      throw new ErrorBase(error, 502);
    }
  }
}

export type Llamada = {
  token: string;
  apikey: string;
  id: string;
  correo?: string;
  sesion?: string;
};

/// Llama a una función de la base de datos. Con [como], como el usuario que
/// llama (se aplican sus permisos); sin él, con la clave de servicio.
export async function rpc<T>(
  nombre: string,
  parametros: Record<string, unknown>,
  como?: Llamada,
): Promise<T> {
  const respuesta = await fetch(`${URL_SUPABASE}/rest/v1/rpc/${nombre}`, {
    method: "POST",
    headers: {
      apikey: como?.apikey ?? CLAVE_SERVICIO,
      Authorization: `Bearer ${como?.token ?? CLAVE_SERVICIO}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(parametros),
  });
  const datos = await respuesta.json().catch(() => null);
  if (!respuesta.ok) {
    throw new ErrorBase(datos?.message ?? "Error de la base de datos.", 400);
  }
  return datos as T;
}

/// La sesión de quien llama, comprobada contra Supabase Auth.
/// Con [sinSegundoPaso], también una sesión que aún no ha confirmado el código
/// (solo para pedirlo por correo).
export async function quienLlama(peticion: Request, sinSegundoPaso = false): Promise<Llamada> {
  const token = peticion.headers.get("Authorization")?.replace(/^Bearer /, "");
  const apikey = peticion.headers.get("apikey") ?? CLAVE_PUBLICA_ENTORNO;
  if (!token) throw new ErrorBase("Inicia sesión.", 401);
  const respuesta = await fetch(`${URL_SUPABASE}/auth/v1/user`, {
    headers: { apikey, Authorization: `Bearer ${token}` },
  });
  if (!respuesta.ok) throw new ErrorBase("La sesión ha caducado.", 401);
  const { id, email } = await respuesta.json();
  // Auth ya ha validado el token: aquí solo se leen sus datos.
  const { session_id: sesion, aal } = cargaToken(token);
  if (!sinSegundoPaso && await rpc<boolean>("falta_segundo_paso_de", { p_usuario: id, p_sesion: sesion, p_aal: aal })) {
    throw new ErrorBase("Confirma tu identidad con el código de tu app de verificación.", 403);
  }
  return { token, apikey, id: id as string, correo: email as string | undefined, sesion };
}

export type Correo = { correo: string; asunto: string; texto: string };
export type Adjunto = { filename: string; content: string }; // contenido en base64

/// Envía cada correo con Resend. [clave] evita duplicados si el mismo aviso se
/// pide dos veces. Un correo que falla no para a los demás: los avisos
/// acompañan, nunca deciden si algo se guardó.
export async function enviarCorreo(
  c: Correo,
  clave: string,
  tipo: TipoCorreo,
  adjuntos: Adjunto[] = [],
): Promise<"aceptado" | "rechazado" | "incierto"> {
  const apiKey = Deno.env.get("RESEND_API_KEY");
  // Sin dominio propio, Resend solo deja enviar desde su dirección de pruebas
  // y solo a la cuenta dueña de la clave.
  const remitente = Deno.env.get("RESEND_FROM") ??
    "Squadra <onboarding@resend.dev>";
  if (!apiKey) return "rechazado";
  // Dominios reservados (RFC 2606) de las cuentas de prueba: nunca reciben, y
  // cada rebote resta reputación al dominio de envío.
  if (/\.(test|example|invalid|localhost)$/i.test(c.correo.trim())) return "rechazado";
  try {
    const respuesta = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
        // Las cabeceras solo admiten ASCII: el asunto puede llevar «€» o
        // tildes, así que la clave va codificada.
        "Idempotency-Key": clave,
      },
      body: JSON.stringify({
        from: remitente,
        to: [c.correo],
        subject: c.asunto,
        text: c.texto + "\n\nAbrir Squadra: " + webSquadra + "entrar",
        html: plantillaCorreo(c.asunto, c.texto, tipo),
        ...(adjuntos.length ? { attachments: adjuntos } : {}),
      }),
    });
    if (respuesta.ok) {
      return "aceptado";
    } else {
      console.error("Resend", respuesta.status);
      return [400, 401, 403, 422, 429].includes(respuesta.status) ? "rechazado" : "incierto";
    }
  } catch (error) {
    // Un correo que no sale nunca deshace ni repite lo que ya se guardó.
    console.error("Resend", error);
    return "incierto";
  }

}

export async function enviarCorreos(correos: Correo[], clave: string, tipo: TipoCorreo) {
  let enviados = 0;
  for (const c of correos) {
    const id = encodeURIComponent(`${clave}-${c.correo}-${c.asunto}`).slice(0, 256);
    if (await enviarCorreo(c, id, tipo) === "aceptado") enviados++;
  }
  return { enviados, fallidos: correos.length - enviados };
}
