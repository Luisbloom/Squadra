// Pagar una cuota con tarjeta (Stripe en modo prueba). La base de datos
// comprueba el importe mostrado al jugador y reserva el cargo exacto. Luego
// aquí se crea la página de pago de Stripe. El pago se confirma solo cuando
// Stripe avisa al webhook.
import {
  cors,
  ErrorBase,
  json,
  quienLlama,
  rpc,
} from "../_compartido/servidor.ts";
import { webSquadra } from "../_compartido/plantilla_correo.ts";

const STRIPE = "https://api.stripe.com/v1";

type Reserva = {
  pago_id: string;
  importe_centimos: number;
  sesion: string | null;
};

type Checkout = {
  vuelta: string;
  correo: string | null;
  concepto: string;
  expira_el: string;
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

async function stripe(ruta: string, formulario?: URLSearchParams, pago?: string) {
  const clave = claveStripe();
  const respuesta = await fetch(`${STRIPE}${ruta}`, {
    method: formulario ? "POST" : "GET",
    headers: {
      Authorization: `Bearer ${clave}`,
      "Content-Type": "application/x-www-form-urlencoded",
      ...(pago ? { "Idempotency-Key": `squadra-checkout-${pago}` } : {}),
    },
    body: formulario,
  });
  const datos = await respuesta.json();
  if (!respuesta.ok) {
    console.error("Stripe", respuesta.status, datos?.error?.message);
    // Un parámetro inválido impide crear la sesión. En caso de conflicto,
    // error de red o respuesta incierta, se conserva la misma reserva.
    if (pago && respuesta.status === 400 && datos?.error?.type === "invalid_request_error"
        && datos.error.code === "amount_too_small") {
      await rpc("descartar_checkout_no_creado", { p_pago: pago });
    }
    throw new ErrorBase("Stripe no ha podido abrir el pago.", 502);
  }
  return datos;
}

/// Vuelta tras pagar: la misma pantalla de la app web (o localhost al
/// desarrollar; la raíz es la landing, así que pasa a /entrar), o una
/// página sencilla del propio servidor para el móvil. Nunca otra web: Stripe
/// redirigiría allí al jugador.
export function vuelta(pedida: unknown, servidor = Deno.env.get("SUPABASE_URL")) {
  if (typeof pedida === "string" && URL.canParse(pedida)) {
    const url = new URL(pedida);
    const local = url.protocol === "http:" && ["localhost", "127.0.0.1"].includes(url.hostname);
    if (local || url.origin === new URL(webSquadra).origin) {
      return url.origin + (url.pathname === "/" ? "/entrar" : url.pathname);
    }
  }
  return `${servidor}/functions/v1/stripe-webhook`;
}

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    // Antes de reservar nada: sin Stripe configurado no se bloquea la cuota.
    claveStripe();
    const llamada = await quienLlama(peticion);
    const cuerpo = await peticion.json();
    const { temporada, cuota, pago, importe_esperado } = cuerpo;
    if ([temporada, cuota, pago].some((v) => typeof v !== "string") ||
        !Number.isSafeInteger(importe_esperado) || importe_esperado <= 0) {
      throw new ErrorBase("Pago no válido.", 400);
    }
    const [reserva] = await rpc<Reserva[]>(
      "iniciar_pago_tarjeta",
      { p_temporada: temporada, p_id: pago, p_cuota: cuota, p_importe_esperado: importe_esperado },
      llamada,
    );
    if (reserva.sesion) {
      // Ya había una página de pago abierta para esta cuota: se reutiliza.
      const sesion = await stripe(`/checkout/sessions/${reserva.sesion}`);
      if (sesion.status === "open") return json({ url: sesion.url });
      if (sesion.status === "expired") {
        await rpc("cancelar_pago_tarjeta", { p_pago: reserva.pago_id, p_sesion: sesion.id });
      }
      throw new ErrorBase(
        sesion.status === "complete"
          ? "Ese pago ya se ha hecho; se apuntará en un momento."
          : "El pago anterior ha caducado. Vuelve a abrir la cuota.",
        409,
      );
    }
    const [checkout] = await rpc<Checkout[]>("preparar_checkout", {
      p_pago: reserva.pago_id, p_vuelta: vuelta(cuerpo.vuelta), p_correo: llamada.correo ?? null,
    });
    const expira = Date.parse(checkout.expira_el);
    // La preparación fija el vencimiento una hora después. Dejar margen
    // antes de que Stripe pueda eliminar su clave tras 24 horas.
    if (!Number.isFinite(expira) || Date.now() >= expira + 22 * 3600_000) {
      throw new ErrorBase("El responsable debe revisar el estado de este pago.", 409);
    }
    const sesion = await stripe(
      "/checkout/sessions",
      new URLSearchParams({
        mode: "payment",
        "line_items[0][quantity]": "1",
        "line_items[0][price_data][currency]": "eur",
        "line_items[0][price_data][unit_amount]": String(
          reserva.importe_centimos,
        ),
        "line_items[0][price_data][product_data][name]": checkout.concepto,
        "adaptive_pricing[enabled]": "false",
        client_reference_id: reserva.pago_id,
        // La página de pago sale ya con el correo del jugador.
        ...(checkout.correo ? { customer_email: checkout.correo } : {}),
        "metadata[pago]": reserva.pago_id,
        success_url: checkout.vuelta,
        cancel_url: checkout.vuelta,
        expires_at: String(Math.floor(expira / 1000)),
      }),
      reserva.pago_id,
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
