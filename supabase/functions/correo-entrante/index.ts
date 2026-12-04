// Buzón de privacidad: Resend recibe el correo en privacidad@avisos.lmpablos.com
// y avisa aquí (webhook «email.received»). Esta función lo reenvía al buzón del
// autor, con «Responder a» apuntando a quien escribió. Secretos:
//   RESEND_WEBHOOK_SECRET  firma del webhook (whsec_…)
//   RESEND_LECTURA_KEY     clave de acceso completo: leer el correo recibido
//   CORREO_REENVIO         buzón al que se reenvía
// El envío usa RESEND_API_KEY y RESEND_FROM, como el resto de correos.
// shortcut: los adjuntos no se reenvían (solo se citan sus nombres); si
// alguien los necesita, están en Resend → Emails → Receiving.
import { firmaValida } from "./firma.ts";

const RESEND = "https://api.resend.com";

type Recibido = {
  from: string;
  to: string[];
  subject: string | null;
  text: string | null;
  attachments?: { filename: string }[];
};

Deno.serve(async (peticion) => {
  if (peticion.method !== "POST") return new Response("Método no permitido", { status: 405 });
  const cuerpo = await peticion.text();
  const secreto = Deno.env.get("RESEND_WEBHOOK_SECRET") ?? "";
  const valida = await firmaValida(secreto, {
    id: peticion.headers.get("svix-id"),
    tiempo: peticion.headers.get("svix-timestamp"),
    firma: peticion.headers.get("svix-signature"),
  }, cuerpo);
  if (!valida) return new Response("Firma no válida", { status: 401 });

  const evento = JSON.parse(cuerpo);
  if (evento.type !== "email.received") return new Response("Ignorado", { status: 200 });

  const lectura = Deno.env.get("RESEND_LECTURA_KEY");
  const envio = Deno.env.get("RESEND_API_KEY");
  const destino = Deno.env.get("CORREO_REENVIO");
  const remitente = Deno.env.get("RESEND_FROM");
  if (!lectura || !envio || !destino || !remitente) {
    console.error("correo-entrante: faltan secretos");
    return new Response("Sin configurar", { status: 503 });
  }

  const id = evento.data.email_id as string;
  const leido = await fetch(`${RESEND}/emails/receiving/${id}`, {
    headers: { Authorization: `Bearer ${lectura}` },
  });
  if (!leido.ok) {
    console.error("Resend lectura", leido.status);
    // Un error hace que Resend repita el aviso más tarde.
    return new Response("No se pudo leer el correo", { status: 502 });
  }
  const correo: Recibido = await leido.json();
  const adjuntos = (correo.attachments ?? []).map((a) => a.filename);
  const texto = [
    `De: ${correo.from}`,
    `Para: ${correo.to.join(", ")}`,
    `Asunto: ${correo.subject ?? "(sin asunto)"}`,
    ...(adjuntos.length ? [`Adjuntos (en Resend): ${adjuntos.join(", ")}`] : []),
    "",
    correo.text ?? "(Sin texto: ábrelo en Resend → Emails → Receiving.)",
  ].join("\n");

  const enviado = await fetch(`${RESEND}/emails`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${envio}`,
      "Content-Type": "application/json",
      // El mismo aviso repetido no envía dos copias.
      "Idempotency-Key": `reenvio-privacidad/${id}`,
    },
    body: JSON.stringify({
      from: remitente,
      to: [destino],
      reply_to: correo.from,
      subject: `[Squadra privacidad] ${correo.subject ?? "(sin asunto)"}`.slice(0, 250),
      text: texto,
    }),
  });
  if (!enviado.ok) {
    console.error("Resend envío", enviado.status);
    return new Response("No se pudo reenviar", { status: 502 });
  }
  return new Response("Reenviado", { status: 200 });
});
