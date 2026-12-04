// Firma de los webhooks de Resend (formato Svix): HMAC-SHA256 en base64 de
// «id.timestamp.cuerpo» con el secreto «whsec_…». Se rechazan los avisos de
// más de 5 minutos para que no se puedan reenviar más tarde.

const MARGEN_SEGUNDOS = 5 * 60;

function base64(bytes: ArrayBuffer) {
  return btoa(String.fromCharCode(...new Uint8Array(bytes)));
}

function iguales(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diferencia = 0;
  for (let i = 0; i < a.length; i++) diferencia |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diferencia === 0;
}

export async function firmaValida(
  secreto: string,
  cabeceras: { id: string | null; tiempo: string | null; firma: string | null },
  cuerpo: string,
  ahora = Date.now() / 1000,
): Promise<boolean> {
  const { id, tiempo, firma } = cabeceras;
  if (!id || !tiempo || !firma || !secreto.startsWith("whsec_")) return false;
  const segundos = Number(tiempo);
  if (!Number.isFinite(segundos) || Math.abs(ahora - segundos) > MARGEN_SEGUNDOS) return false;
  const clave = await crypto.subtle.importKey(
    "raw",
    Uint8Array.from(atob(secreto.slice(6)), (c) => c.charCodeAt(0)),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const esperada = base64(
    await crypto.subtle.sign("HMAC", clave, new TextEncoder().encode(`${id}.${tiempo}.${cuerpo}`)),
  );
  // La cabecera puede traer varias firmas («v1,xxx v1,yyy») al rotar el secreto.
  return firma.split(" ").some((parte) => {
    const [version, valor] = parte.split(",");
    return version === "v1" && valor !== undefined && iguales(valor, esperada);
  });
}
