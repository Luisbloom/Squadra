// Descarga del recibo en PDF de un pago. La base de datos solo devuelve los
// datos a quien pagó; con cualquier otra sesión el recibo no existe.
import { cors, ErrorBase, json, quienLlama, rpc } from "../_compartido/servidor.ts";
import { type DatosRecibo, reciboPdf } from "../_compartido/recibo_pdf.ts";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const quien = await quienLlama(peticion);
    const { pago } = await peticion.json().catch(() => ({}));
    if (typeof pago !== "string" || !uuid.test(pago)) {
      throw new ErrorBase("Falta el pago.", 400);
    }
    const [datos] = await rpc<DatosRecibo[]>("datos_recibo", { p_pago: pago }, quien);
    if (!datos) throw new ErrorBase("Ese recibo no existe o no es tuyo.", 404);
    return new Response(reciboPdf(datos), {
      headers: {
        ...cors,
        // octet-stream: el cliente de Supabase solo entrega bytes con este tipo.
        "Content-Type": "application/octet-stream",
        "Content-Disposition": `attachment; filename="recibo-${datos.numero}.pdf"`,
      },
    });
  } catch (error) {
    if (error instanceof ErrorBase) return json({ error: error.message }, error.estado);
    console.error(error);
    return json({ error: "No se pudo generar el recibo." }, 500);
  }
});
