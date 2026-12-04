// deno test --no-npm --no-remote supabase/functions/push/fcm_test.ts
import { codigoFcm, jwtCuenta } from "./fcm.ts";
import { base64url, desdeBase64url } from "./web_push.ts";

function assert(condicion: unknown, mensaje = "Comprobación fallida"): asserts condicion {
  if (!condicion) throw new Error(mensaje);
}

Deno.test("la cuenta de servicio firma un JWT válido para Google", async () => {
  const par = await crypto.subtle.generateKey(
    { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
    true, ["sign", "verify"],
  );
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", par.privateKey));
  const b64 = btoa(String.fromCharCode(...pkcs8)).replace(/(.{64})/g, "$1\n");
  const cuenta = {
    project_id: "squadra-prueba",
    client_email: "push@squadra-prueba.iam.gserviceaccount.com",
    private_key: `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----\n`,
  };
  const jwt = await jwtCuenta(cuenta, Date.UTC(2026, 11, 3));
  const [h, p, s] = jwt.split(".");
  const datos = JSON.parse(new TextDecoder().decode(desdeBase64url(p)));
  assert(datos.iss === cuenta.client_email && datos.aud === "https://oauth2.googleapis.com/token");
  assert(datos.exp - datos.iat === 3600 && datos.scope.endsWith("firebase.messaging"));
  assert(await crypto.subtle.verify(
    "RSASSA-PKCS1-v1_5", par.publicKey, desdeBase64url(s), new TextEncoder().encode(`${h}.${p}`),
  ));
  assert(base64url(desdeBase64url(h)) === h);
});

Deno.test("traduce las respuestas de FCM", () => {
  assert(codigoFcm(200, "{}") === 200);
  assert(codigoFcm(404, '{"error":{"status":"NOT_FOUND"}}') === 410);
  assert(codigoFcm(400, '{"error":{"details":[{"errorCode":"UNREGISTERED"}]}}') === 410);
  assert(codigoFcm(400, '{"error":{"message":"The registration token is not a valid FCM registration token"}}') === 410);
  assert(codigoFcm(400, '{"error":{"message":"Invalid JSON payload"}}') === 400);
  assert(codigoFcm(503, "") === 503);
});
