// Avisos de Stripe. Solo se aceptan con una firma válida (secreto del webhook)
// y de hace menos de cinco minutos. Un cobro completado confirma el pago una
// sola vez aunque el aviso llegue repetido; una sesión caducada lo cancela.
// Por GET enseña la página de vuelta del móvil tras pagar.
import { rpc } from "../_compartido/servidor.ts";
import { enviarRecibos } from "../_compartido/recibos.ts";

const codificador = new TextEncoder();

function hex(bytes: ArrayBuffer) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/// Compara sin cortar en la primera diferencia, para no dar pistas por tiempo.
function iguales(a: string, b: string) {
  if (a.length !== b.length) return false;
  let distinto = 0;
  for (let i = 0; i < a.length; i++) distinto |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return distinto === 0;
}

/// Cabecera «t=…,v1=…»: HMAC-SHA256 de «t.cuerpo» con el secreto del webhook.
export async function firmaValida(
  cuerpo: string,
  cabecera: string | null,
  secreto: string,
  ahora = Date.now(),
) {
  if (!cabecera) return false;
  const partes = cabecera.split(",").map((p) => p.split("="));
  const t = partes.find(([k]) => k === "t")?.[1];
  const firmas = partes.filter(([k]) => k === "v1").map(([, v]) => v);
  if (!t || !/^\d+$/.test(t) || firmas.length === 0) return false;
  if (Math.abs(ahora / 1000 - Number(t)) > 300) return false;
  const clave = await crypto.subtle.importKey(
    "raw",
    codificador.encode(secreto),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const esperada = hex(
    await crypto.subtle.sign("HMAC", clave, codificador.encode(`${t}.${cuerpo}`)),
  );
  return firmas.some((f) => iguales(f, esperada));
}

Deno.serve(async (peticion) => {
  if (peticion.method === "GET") {
    return new Response(
      "Vuelve a Squadra para consultar el estado de tu cuota.",
      { headers: { "Content-Type": "text/plain; charset=utf-8" } },
    );
  }
  const secreto = Deno.env.get("STRIPE_WEBHOOK_SECRET");
  const cuerpo = await peticion.text();
  if (
    !secreto ||
    !(await firmaValida(cuerpo, peticion.headers.get("Stripe-Signature"), secreto))
  ) {
    return new Response("Firma no válida.", { status: 400 });
  }
  const evento = JSON.parse(cuerpo);
  const sesion = evento.data?.object;
  const pago = sesion?.metadata?.pago;
  if (!pago) return new Response("Sin pago de Squadra.", { status: 200 });
  try {
    // Con tarjeta llega «completed» ya pagado; con métodos que tardan
    // (transferencia, SEPA…) el cobro llega después en «async_payment_succeeded».
    if (
      (evento.type === "checkout.session.completed" ||
        evento.type === "checkout.session.async_payment_succeeded") &&
      sesion.payment_status === "paid"
    ) {
      if (sesion.currency !== "eur" || !Number.isSafeInteger(sesion.amount_total) ||
          sesion.amount_total <= 0) {
        return new Response("Importe o moneda de Checkout no válidos.", { status: 400 });
      }
      await rpc("confirmar_pago_tarjeta", {
        p_pago: pago,
        p_sesion: sesion.id,
        p_importe_centimos: sesion.amount_total,
      });
      // La confirmación y su recibo se guardan en una transacción.
      // Si el envío falla, el cron retoma la reserva pendiente.
      await enviarRecibos(pago);
    } else if (
      evento.type === "checkout.session.expired" ||
      evento.type === "checkout.session.async_payment_failed"
    ) {
      await rpc("cancelar_pago_tarjeta", { p_pago: pago, p_sesion: sesion.id });
    }
    return new Response("ok", { status: 200 });
  } catch (error) {
    // Stripe reintentará el aviso.
    console.error(error);
    return new Response("Error al apuntar el pago.", { status: 500 });
  }
});
