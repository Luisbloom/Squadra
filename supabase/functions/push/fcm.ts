// Entrega a Android con Firebase Cloud Messaging (API HTTP v1). La cuenta de
// servicio se firma con WebCrypto para pedir un token OAuth a Google.
import { base64url, type Bytes } from "./web_push.ts";

export type CuentaServicio = { project_id: string; client_email: string; private_key: string };

const texto = (t: string): Bytes => Uint8Array.from(new TextEncoder().encode(t));

function pem(clave: string): Bytes {
  const cuerpo = clave.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  return Uint8Array.from(atob(cuerpo), (c) => c.charCodeAt(0));
}

/// JWT RS256 que se cambia por un token de acceso de Google.
export async function jwtCuenta(cuenta: CuentaServicio, ahora = Date.now()): Promise<string> {
  const clave = await crypto.subtle.importKey(
    "pkcs8", pem(cuenta.private_key), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const trozo = (obj: unknown) => base64url(texto(JSON.stringify(obj)));
  const segundos = Math.floor(ahora / 1000);
  const sinFirma = trozo({ alg: "RS256", typ: "JWT" }) + "." + trozo({
    iss: cuenta.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: segundos,
    exp: segundos + 3600,
  });
  const firma = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", clave, texto(sinFirma)));
  return `${sinFirma}.${base64url(firma)}`;
}

export async function tokenAcceso(cuenta: CuentaServicio): Promise<string> {
  const respuesta = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    signal: AbortSignal.timeout(8000),
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: await jwtCuenta(cuenta),
    }),
  });
  const datos = await respuesta.json().catch(() => null);
  if (!respuesta.ok || !datos?.access_token) throw new Error("Google no dio el token de FCM.");
  return datos.access_token as string;
}

/// Envía un aviso y devuelve un código al estilo Web Push: 410 si el token ya
/// no existe (se borra el dispositivo), 2xx si llegó y otro código para reintentar.
export async function enviarFcm(
  cuenta: CuentaServicio,
  acceso: string,
  token: string,
  aviso: { titulo: string; cuerpo: string; ruta: string },
): Promise<number> {
  const respuesta = await fetch(
    `https://fcm.googleapis.com/v1/projects/${cuenta.project_id}/messages:send`,
    {
      method: "POST",
      signal: AbortSignal.timeout(8000),
      headers: { Authorization: `Bearer ${acceso}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: aviso.titulo, body: aviso.cuerpo },
          data: { ruta: aviso.ruta },
          android: { priority: "HIGH", ttl: "86400s" },
        },
      }),
    },
  );
  const cuerpo = await respuesta.text();
  return codigoFcm(respuesta.status, cuerpo);
}

export function codigoFcm(estado: number, cuerpo: string): number {
  if (estado === 404 || cuerpo.includes("UNREGISTERED")) return 410;
  // Un token mal formado tampoco se va a arreglar solo.
  if (estado === 400 && /registration token/i.test(cuerpo)) return 410;
  return estado;
}
