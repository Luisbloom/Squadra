// deno test --no-npm --no-remote supabase/functions/push/web_push_test.ts
import { base64url, type Bytes, cifrar, clavePublica, desdeBase64url, vapid } from "./web_push.ts";

function assert(condicion: unknown, mensaje = "Comprobación fallida"): asserts condicion {
  if (!condicion) throw new Error(mensaje);
}

async function hkdf(sal: Bytes, material: Bytes, info: string, bytes: number) {
  const clave = await crypto.subtle.importKey("raw", material, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits(
    { name: "HKDF", hash: "SHA-256", salt: sal, info: new TextEncoder().encode(info) }, clave, bytes * 8,
  ));
}

// Descifra como lo haría el navegador (RFC 8291), escrito aparte del cifrado.
async function descifrar(datos: Bytes, privada: CryptoKey, publica: Bytes, auth: Bytes) {
  const sal = datos.slice(0, 16);
  const largo = datos[20];
  const publicaServidor = datos.slice(21, 21 + largo);
  const servidor = await crypto.subtle.importKey("raw", publicaServidor, { name: "ECDH", namedCurve: "P-256" }, false, []);
  const compartido = new Uint8Array(await crypto.subtle.deriveBits({ name: "ECDH", public: servidor }, privada, 256));
  const info = Uint8Array.from([...new TextEncoder().encode("WebPush: info\0"), ...publica, ...publicaServidor]);
  const claveIkm = await crypto.subtle.importKey("raw", compartido, "HKDF", false, ["deriveBits"]);
  const ikm = new Uint8Array(await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt: auth, info }, claveIkm, 256));
  const cek = await hkdf(sal, ikm, "Content-Encoding: aes128gcm\0", 16);
  const nonce = await hkdf(sal, ikm, "Content-Encoding: nonce\0", 12);
  const aes = await crypto.subtle.importKey("raw", cek, "AES-GCM", false, ["decrypt"]);
  const claro = new Uint8Array(await crypto.subtle.decrypt({ name: "AES-GCM", iv: nonce }, aes, datos.slice(21 + largo)));
  assert(claro[claro.length - 1] === 2, "Falta el delimitador del último registro");
  return new TextDecoder().decode(claro.slice(0, -1));
}

Deno.test("el navegador descifra el aviso", async () => {
  const navegador = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]);
  const publica = new Uint8Array(await crypto.subtle.exportKey("raw", navegador.publicKey));
  const auth = crypto.getRandomValues(new Uint8Array(16));
  const mensaje = JSON.stringify({ titulo: "Estás convocado: Final", cuerpo: "Mañana · ñ" });
  const cifrado = await cifrar(mensaje, base64url(publica), base64url(auth));
  assert(new DataView(cifrado.buffer).getUint32(16) === 4096);
  assert(await descifrar(cifrado, navegador.privateKey, publica, auth) === mensaje);
});

Deno.test("la firma VAPID se verifica con la clave pública", async () => {
  const par = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const jwk = await crypto.subtle.exportKey("jwk", par.privateKey);
  const k = clavePublica(jwk);
  assert(/^[A-Za-z0-9_-]{87}$/.test(k), k);
  const cabecera = await vapid(new URL("https://fcm.googleapis.com/fcm/send/abc"), jwk, "mailto:a@b.es");
  const [, t, clave] = cabecera.match(/^vapid t=([^,]+), k=(.+)$/)!;
  assert(clave === k);
  const [h, p, s] = t.split(".");
  const datos = JSON.parse(new TextDecoder().decode(desdeBase64url(p)));
  assert(datos.aud === "https://fcm.googleapis.com" && datos.sub === "mailto:a@b.es");
  const publica = await crypto.subtle.importKey(
    "raw", desdeBase64url(k), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"],
  );
  assert(await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" }, publica, desdeBase64url(s), new TextEncoder().encode(`${h}.${p}`),
  ));
});
