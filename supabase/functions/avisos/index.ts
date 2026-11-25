// Avisos por correo que pide la app después de guardar algo: una invitación,
// una cuota nueva, un pago que hay que confirmar o el recibo de un pago
// confirmado. La base de datos decide a quién va y qué dice, y solo si quien
// llama es quien hizo lo que se avisa.
import {
  type Correo,
  cors,
  enviarCorreos,
  ErrorBase,
  json,
  quienLlama,
  rpc,
} from "../_compartido/servidor.ts";

const TIPOS = new Set(["invitacion", "cuota", "pago", "recibo"]);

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
    return json(await enviarCorreos(correos, `${tipo}-${id}`));
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
