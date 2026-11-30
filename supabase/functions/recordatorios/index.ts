// Recordatorio diario de cuotas vencidas, una sola vez por cargo. Lo llama
// pg_cron con un secreto que guarda la base de datos (Vault); nadie más puede.
import { type Correo, enviarCorreo, rpc } from "../_compartido/servidor.ts";
import { enviarRecibos } from "../_compartido/recibos.ts";

type Reserva = Correo & { cuota: string; usuario: string; reserva: string };

Deno.serve(async (peticion) => {
  const secreto = await rpc<string>("secreto_recordatorios", {});
  const recibido = peticion.headers.get("x-squadra-cron");
  if (!secreto || recibido !== secreto) {
    return new Response("No autorizado.", { status: 401 });
  }
  const correos = await rpc<Reserva[]>("reservar_recordatorios", {});
  let enviados = 0;
  for (const c of correos) {
    const estado = await enviarCorreo(c, `vencida-${c.cuota}-${c.usuario}`, "recordatorio");
    await rpc("finalizar_recordatorio", {
      p_cuota: c.cuota, p_usuario: c.usuario, p_reserva: c.reserva, p_estado: estado,
    });
    if (estado === "aceptado") enviados++;
  }
  const recibos = await enviarRecibos();
  const resultado = { enviados, fallidos: correos.length - enviados, recibos };
  return new Response(JSON.stringify(resultado), {
    headers: { "Content-Type": "application/json" },
  });
});
