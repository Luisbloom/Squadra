// Lo que comparten las Edge Functions de Squadra: llamadas a la base de datos,
// identificar a quien llama y enviar correos con Resend. Las claves secretas
// solo se leen aquí, del entorno del servidor; nunca llegan a la app.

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

export type Llamada = {
  token: string;
  apikey: string;
  id: string;
  correo?: string;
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
export async function quienLlama(peticion: Request): Promise<Llamada> {
  const token = peticion.headers.get("Authorization")?.replace(/^Bearer /, "");
  const apikey = peticion.headers.get("apikey") ?? CLAVE_PUBLICA_ENTORNO;
  if (!token) throw new ErrorBase("Inicia sesión.", 401);
  const respuesta = await fetch(`${URL_SUPABASE}/auth/v1/user`, {
    headers: { apikey, Authorization: `Bearer ${token}` },
  });
  if (!respuesta.ok) throw new ErrorBase("La sesión ha caducado.", 401);
  const { id, email } = await respuesta.json();
  return { token, apikey, id: id as string, correo: email as string | undefined };
}

export type Correo = { correo: string; asunto: string; texto: string };

function escapar(texto: string) {
  return texto.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(
    />/g,
    "&gt;",
  );
}

/// Envía cada correo con Resend. [clave] evita duplicados si el mismo aviso se
/// pide dos veces. Un correo que falla no para a los demás: los avisos
/// acompañan, nunca deciden si algo se guardó.
export async function enviarCorreos(correos: Correo[], clave: string) {
  const apiKey = Deno.env.get("RESEND_API_KEY");
  // Sin dominio propio, Resend solo deja enviar desde su dirección de pruebas
  // y solo a la cuenta dueña de la clave.
  const remitente = Deno.env.get("RESEND_FROM") ??
    "Squadra <onboarding@resend.dev>";
  if (!apiKey) return { enviados: 0, fallidos: correos.length };
  let enviados = 0;
  for (const c of correos) {
    const respuesta = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
        "Idempotency-Key": `${clave}-${c.correo}-${c.asunto}`.slice(0, 256),
      },
      body: JSON.stringify({
        from: remitente,
        to: [c.correo],
        subject: c.asunto,
        text: c.texto,
        html: `<div style="font-family:sans-serif;font-size:15px;line-height:1.5">${
          escapar(c.texto).replace(/\n/g, "<br>")
        }</div>`,
      }),
    });
    if (respuesta.ok) {
      enviados++;
    } else {
      console.error("Resend", respuesta.status, await respuesta.text());
    }
  }
  return { enviados, fallidos: correos.length - enviados };
}
