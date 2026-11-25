// Recordatorio diario de cuotas vencidas, una sola vez por cargo. Lo llama
// pg_cron con un secreto que guarda la base de datos (Vault); nadie más puede.
import { type Correo, enviarCorreos, rpc } from "../_compartido/servidor.ts";

Deno.serve(async (peticion) => {
  const secreto = await rpc<string>("secreto_recordatorios", {});
  const recibido = peticion.headers.get("x-squadra-cron");
  if (!secreto || recibido !== secreto) {
    return new Response("No autorizado.", { status: 401 });
  }
  const correos = await rpc<Correo[]>("recordatorios_vencidos", {});
  const hoy = new Date().toISOString().slice(0, 10);
  const resultado = await enviarCorreos(correos, `vencida-${hoy}`);
  return new Response(JSON.stringify(resultado), {
    headers: { "Content-Type": "application/json" },
  });
});
