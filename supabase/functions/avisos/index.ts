// La app solicita avisos de invitación o de cuota nueva. Los recibos de
// cobros se generan al confirmar el evento firmado de Stripe.
import {
  type Correo,
  cors,
  enviarCorreos,
  ErrorBase,
  json,
  quienLlama,
  rpc,
} from "../_compartido/servidor.ts";

const TIPOS = new Set(["invitacion", "cuota"]);

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const { id: actor } = await quienLlama(peticion);
    const { tipo, id, codigo } = await peticion.json();
    if (!TIPOS.has(tipo) || typeof id !== "string") {
      throw new ErrorBase("Aviso no válido.", 400);
    }
    const correos = await rpc<Correo[]>("correos_aviso", {
      p_actor: actor,
      p_tipo: tipo,
      p_id: id,
      p_codigo: typeof codigo === "string" ? codigo : null,
    });
    return json(await enviarCorreos(correos, `${tipo}-${id}`, tipo));
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
