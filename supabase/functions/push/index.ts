// Entrega los avisos push que la base de datos dejó en cola. Solo la llama el
// cron de la base de datos, con el mismo secreto que los recordatorios.
import { rpc } from "../_compartido/servidor.ts";
import { webSquadra } from "../_compartido/plantilla_correo.ts";
import { cifrar, vapid } from "./web_push.ts";
import { type CuentaServicio, enviarFcm, tokenAcceso } from "./fcm.ts";

type Aviso = {
  id: number;
  reserva: string;
  endpoint: string;
  p256dh: string;
  auth: string;
  titulo: string;
  cuerpo: string;
  ruta: string;
};

// Mismos servicios que acepta activar_push en la base de datos.
function admitido(url: URL) {
  return url.protocol === "https:" && !url.port && !url.username && !url.password &&
    /^(fcm\.googleapis\.com|(?:updates|[a-z0-9-]+)\.push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)$/
      .test(url.hostname);
}

// Firebase solo se configura para la APK; sin él, los avisos web siguen saliendo.
const cuentaFcm = JSON.parse(Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "null") as CuentaServicio | null;
let accesoFcm: Promise<string> | null = null;

async function entregarAndroid(aviso: Aviso): Promise<number> {
  if (!cuentaFcm) return 503;
  try {
    accesoFcm ??= tokenAcceso(cuentaFcm);
    return await enviarFcm(cuentaFcm, await accesoFcm, aviso.endpoint.slice(4), aviso);
  } catch {
    accesoFcm = null;
    return 503;
  }
}

async function entregar(aviso: Aviso, jwk: JsonWebKey): Promise<number> {
  if (aviso.endpoint.startsWith("fcm:")) return entregarAndroid(aviso);
  try {
    const url = new URL(aviso.endpoint);
    if (!admitido(url)) return 410;
    const cuerpo = await cifrar(
      JSON.stringify({ titulo: aviso.titulo, cuerpo: aviso.cuerpo, ruta: aviso.ruta }),
      aviso.p256dh,
      aviso.auth,
    );
    const respuesta = await fetch(url, {
      method: "POST",
      redirect: "error",
      signal: AbortSignal.timeout(8000),
      headers: {
        Authorization: await vapid(url, jwk, webSquadra),
        "Content-Encoding": "aes128gcm",
        "Content-Type": "application/octet-stream",
        TTL: "86400",
        Urgency: "normal",
      },
      body: cuerpo,
    });
    await respuesta.body?.cancel();
    return respuesta.status;
  } catch {
    return 503; // se reintenta más tarde
  }
}

Deno.serve(async (peticion) => {
  const secreto = await rpc<string>("secreto_recordatorios", {});
  if (!secreto || peticion.headers.get("x-squadra-cron") !== secreto) {
    return new Response("No autorizado.", { status: 401 });
  }
  const jwk = JSON.parse(Deno.env.get("SQUADRA_VAPID_JWK") ?? "null") as JsonWebKey | null;
  if (!jwk?.d) return new Response("Falta la clave VAPID.", { status: 503 });
  accesoFcm = null; // un token de acceso por llamada; caduca en una hora
  const avisos = await rpc<Aviso[]>("reservar_push", {});
  let entregados = 0;
  // De cuatro en cuatro, para no pasar del límite de conexiones de la función.
  for (let i = 0; i < avisos.length; i += 4) {
    await Promise.all(avisos.slice(i, i + 4).map(async (aviso) => {
      const codigo = await entregar(aviso, jwk);
      if (codigo >= 200 && codigo < 300) entregados++;
      await rpc("finalizar_push", { p_id: aviso.id, p_reserva: aviso.reserva, p_codigo: codigo });
    }));
  }
  return new Response(JSON.stringify({ entregados, total: avisos.length }), {
    headers: { "Content-Type": "application/json" },
  });
});
