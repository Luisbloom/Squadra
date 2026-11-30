import { type Correo, enviarCorreo, rpc } from "./servidor.ts";

type Recibo = Correo & { pago: string; reserva: string };

export async function enviarRecibos(pago: string | null = null) {
  const recibos = await rpc<Recibo[]>("reservar_recibos_tarjeta", { p_pago: pago });
  let enviados = 0;
  for (const recibo of recibos) {
    // Conserva la clave del emisor anterior para poder conciliar pagos previos.
    const clave = encodeURIComponent(
      `recibo-${recibo.pago}-${recibo.correo}-${recibo.asunto}`,
    ).slice(0, 256);
    const estado = await enviarCorreo(recibo, clave, "recibo");
    await rpc("finalizar_recibo_tarjeta", {
      p_pago: recibo.pago, p_reserva: recibo.reserva, p_estado: estado,
    });
    if (estado === "aceptado") enviados++;
  }
  return { enviados, fallidos: recibos.length - enviados };
}
