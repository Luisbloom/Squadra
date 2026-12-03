// Web Push sin dependencias: cifrado del mensaje (RFC 8291, aes128gcm) y firma
// VAPID (RFC 8292) con WebCrypto, que ya trae Deno.

const codificador = new TextEncoder();
// Bytes respaldados por un ArrayBuffer, como pide WebCrypto (vale en TS viejo y nuevo).
export type Bytes = ReturnType<typeof Uint8Array.of>;
const texto = (t: string): Bytes => Uint8Array.from(codificador.encode(t));

export function base64url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

export function desdeBase64url(base64: string): Bytes {
  const normal = base64.replaceAll("-", "+").replaceAll("_", "/");
  return Uint8Array.from(atob(normal + "=".repeat((4 - normal.length % 4) % 4)), (c) => c.charCodeAt(0));
}

function unir(...partes: Uint8Array[]): Bytes {
  const total = new Uint8Array(partes.reduce((n, p) => n + p.length, 0));
  let i = 0;
  for (const p of partes) {
    total.set(p, i);
    i += p.length;
  }
  return total;
}

async function hkdf(sal: Bytes, material: Bytes, info: Bytes, bytes: number): Promise<Bytes> {
  const clave = await crypto.subtle.importKey("raw", material, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(
    await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt: sal, info }, clave, bytes * 8),
  );
}

/// Cifra [mensaje] para la suscripción (claves p256dh y auth del navegador).
export async function cifrar(mensaje: string, p256dh: string, auth: string): Promise<Bytes> {
  const publicaNavegador = desdeBase64url(p256dh);
  const secreto = desdeBase64url(auth);
  const efimera = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]);
  const publicaServidor = new Uint8Array(await crypto.subtle.exportKey("raw", efimera.publicKey));
  const destino = await crypto.subtle.importKey(
    "raw", publicaNavegador, { name: "ECDH", namedCurve: "P-256" }, false, [],
  );
  const compartido = new Uint8Array(
    await crypto.subtle.deriveBits({ name: "ECDH", public: destino }, efimera.privateKey, 256),
  );
  const ikm = await hkdf(
    secreto, compartido,
    unir(texto("WebPush: info\0"), publicaNavegador, publicaServidor), 32,
  );
  const sal = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(sal, ikm, texto("Content-Encoding: aes128gcm\0"), 16);
  const nonce = await hkdf(sal, ikm, texto("Content-Encoding: nonce\0"), 12);
  const claveAes = await crypto.subtle.importKey("raw", cek, "AES-GCM", false, ["encrypt"]);
  // Un solo registro: el mensaje seguido del delimitador 0x02.
  const cifrado = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv: nonce }, claveAes, unir(texto(mensaje), new Uint8Array([2])),
    ),
  );
  const cabecera = new Uint8Array(21);
  cabecera.set(sal);
  new DataView(cabecera.buffer).setUint32(16, 4096);
  cabecera[20] = publicaServidor.length;
  return unir(cabecera, publicaServidor, cifrado);
}

/// Cabecera Authorization VAPID para el servicio de avisos de [endpoint].
export async function vapid(endpoint: URL, jwk: JsonWebKey, contacto: string): Promise<string> {
  const privada = await crypto.subtle.importKey("jwk", jwk, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const trozo = (obj: unknown) => base64url(texto(JSON.stringify(obj)));
  const sinFirma = trozo({ typ: "JWT", alg: "ES256" }) + "." + trozo({
    aud: endpoint.origin,
    exp: Math.floor(Date.now() / 1000) + 12 * 3600,
    sub: contacto,
  });
  const firma = new Uint8Array(
    await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, privada, texto(sinFirma)),
  );
  return `vapid t=${sinFirma}.${base64url(firma)}, k=${clavePublica(jwk)}`;
}

/// Clave pública VAPID (la que usa el navegador al suscribirse) a partir del JWK.
export function clavePublica(jwk: JsonWebKey): string {
  return base64url(unir(new Uint8Array([4]), desdeBase64url(jwk.x!), desdeBase64url(jwk.y!)));
}
