// deno test supabase/functions/correo-entrante/firma_test.ts
// Vector calculado aparte con node:crypto (HMAC-SHA256, como Svix).
import { firmaValida } from "./firma.ts";

function assert(condicion: unknown, mensaje = "Comprobación fallida"): asserts condicion {
  if (!condicion) throw new Error(mensaje);
}

const secreto = "whsec_Y2xhdmUtZGUtcHJ1ZWJhLTEyMzQ1Njc4OTA=";
const cuerpo = '{"type":"email.received"}';
const buena = "v1,pdkZUD7y/eLrasgnyI6abHjotm71qINlHE7wPtMSxkg=";
const cabeceras = (firma: string, tiempo = "1700000000") => ({ id: "msg_1", tiempo, firma });
const ahora = 1700000060;

Deno.test("acepta la firma correcta, también entre varias", async () => {
  assert(await firmaValida(secreto, cabeceras(buena), cuerpo, ahora));
  assert(await firmaValida(secreto, cabeceras(`v1,otra= ${buena}`), cuerpo, ahora));
});

Deno.test("rechaza cuerpo cambiado, firma ajena, aviso viejo y sin secreto", async () => {
  assert(!await firmaValida(secreto, cabeceras(buena), cuerpo + " ", ahora));
  assert(!await firmaValida(secreto, cabeceras("v1,pdkZUD7y/eLrasgnyI6abHjotm71qINlHE7wPtMSxkh="), cuerpo, ahora));
  assert(!await firmaValida(secreto, cabeceras(buena), cuerpo, ahora + 600));
  assert(!await firmaValida("", cabeceras(buena), cuerpo, ahora));
  assert(!await firmaValida(secreto, { id: null, tiempo: "1700000000", firma: buena }, cuerpo, ahora));
});
