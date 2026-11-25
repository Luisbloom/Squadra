// Pagar una cuota con tarjeta (Stripe en modo prueba). La base de datos
// reserva el pago con el importe del cargo (la app nunca manda el importe) y
// aquí se crea la página de pago de Stripe. El pago se confirma solo cuando
// Stripe avisa al webhook.
import {
  cors,
  ErrorBase,
  json,
  quienLlama,
  rpc,
} from "../_compartido/servidor.ts";

const STRIPE = "https://api.stripe.com/v1";

type Reserva = {
  pago_id: string;
  importe_centimos: number;
  concepto: string;
  sesion: string | null;
};

function claveStripe() {
  const clave = Deno.env.get("STRIPE_SECRET_KEY");
  if (!clave) throw new ErrorBase("El pago con tarjeta no está configurado.", 503);
  // Solo claves de prueba: Squadra no cobra dinero real.
  if (!clave.startsWith("sk_test_") && !clave.startsWith("rk_test_")) {
    throw new ErrorBase("Solo se admite Stripe en modo prueba.", 503);
  }
  return clave;
}

async function stripe(ruta: string, formulario?: URLSearchParams) {
  const clave = claveStripe();
  const respuesta = await fetch(`${STRIPE}${ruta}`, {
    method: formulario ? "POST" : "GET",
    headers: {
      Authorization: `Bearer ${clave}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: formulario,
  });
  const datos = await respuesta.json();
  if (!respuesta.ok) {
    console.error("Stripe", respuesta.status, datos?.error?.message);
    throw new ErrorBase("Stripe no ha podido abrir el pago.", 502);
  }
  return datos;
}

/// Vuelta tras pagar: la web de la app si la manda (solo http/https), o una
/// página sencilla del propio servidor para el móvil.
function vuelta(pedida: unknown) {
  if (typeof pedida === "string" && /^https?:\/\//.test(pedida)) return pedida;
  return `${Deno.env.get("SUPABASE_URL")}/functions/v1/stripe-webhook`;
}

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    // Antes de reservar nada: sin Stripe configurado no se bloquea la cuota.
    claveStripe();
    const llamada = await quienLlama(peticion);
    const cuerpo = await peticion.json();
    const { temporada, cuota, pago } = cuerpo;
    if ([temporada, cuota, pago].some((v) => typeof v !== "string")) {
      throw new ErrorBase("Pago no válido.", 400);
    }
    const [reserva] = await rpc<Reserva[]>(
      "iniciar_pago_tarjeta",
      { p_temporada: temporada, p_id: pago, p_cuota: cuota },
      llamada,
    );
    if (reserva.sesion) {
      // Ya había una página de pago abierta para esta cuota: se reutiliza.
      const sesion = await stripe(`/checkout/sessions/${reserva.sesion}`);
      if (sesion.status === "open") return json({ url: sesion.url });
      throw new ErrorBase(
        sesion.status === "complete"
          ? "Ese pago ya se ha hecho; se apuntará en un momento."
          : "El pago anterior ha caducado. Vuelve a intentarlo en unos minutos.",
        409,
      );
    }
    const regreso = vuelta(cuerpo.vuelta);
    const sesion = await stripe(
      "/checkout/sessions",
      new URLSearchParams({
        mode: "payment",
        "line_items[0][quantity]": "1",
        "line_items[0][price_data][currency]": "eur",
        "line_items[0][price_data][unit_amount]": String(
          reserva.importe_centimos,
        ),
        "line_items[0][price_data][product_data][name]": reserva.concepto,
        client_reference_id: reserva.pago_id,
        // La página de pago sale ya con el correo del jugador.
        ...(llamada.correo ? { customer_email: llamada.correo } : {}),
        "metadata[pago]": reserva.pago_id,
        success_url: regreso,
        cancel_url: regreso,
        // 31 minutos: la base de datos da el pago por caducado a los 35.
        expires_at: String(Math.floor(Date.now() / 1000) + 31 * 60),
      }),
    );
    await rpc("asociar_sesion_stripe", {
      p_pago: reserva.pago_id,
      p_sesion: sesion.id,
    });
    return json({ url: sesion.url });
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
