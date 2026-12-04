// Genera el par de claves VAPID de los avisos:
//   deno run supabase/functions/push/generar_claves.ts
// La privada va a los secretos de Supabase (SQUADRA_VAPID_JWK) y la pública a
// la base de datos (privado.config_push), de donde la lee la app.
import { clavePublica } from "./web_push.ts";

const par = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign"]);
const jwk = await crypto.subtle.exportKey("jwk", par.privateKey);
console.log(`SQUADRA_VAPID_JWK='${JSON.stringify(jwk)}'`);
console.log(`insert into privado.config_push (clave_publica) values ('${clavePublica(jwk)}');`);
