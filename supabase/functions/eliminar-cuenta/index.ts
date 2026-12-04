// Eliminar la cuenta de quien llama (derecho de supresión del RGPD). La base de
// datos decide qué se borra y qué se anonimiza; aquí se borran antes los
// archivos con la API de Storage, porque borrarlos por SQL dejaría los bytes.
import { cors, ErrorBase, json, quienLlama, rpc } from "../_compartido/servidor.ts";

const URL_SUPABASE = Deno.env.get("SUPABASE_URL")!;
const CLAVE_SERVICIO = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

type Archivo = { bucket: string; ruta: string };

async function borrarArchivos(archivos: Archivo[]) {
  const porBucket = Map.groupBy(archivos, (a) => a.bucket);
  for (const [bucket, lista] of porBucket) {
    const respuesta = await fetch(`${URL_SUPABASE}/storage/v1/object/${bucket}`, {
      method: "DELETE",
      headers: {
        apikey: CLAVE_SERVICIO,
        Authorization: `Bearer ${CLAVE_SERVICIO}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ prefixes: lista.map((a) => a.ruta) }),
    });
    if (!respuesta.ok) {
      console.error("Storage", respuesta.status, await respuesta.text());
      // Sin borrar los archivos no se toca la cuenta: se puede reintentar.
      throw new ErrorBase("No se pudo eliminar la cuenta. Vuelve a intentarlo.", 502);
    }
  }
}

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const { id } = await quienLlama(peticion);
    // 1. Comprueba (¿hay que ceder el cargo?) y dice qué archivos borrar.
    const archivos = await rpc<Archivo[]>("eliminar_cuenta", { p_usuario: id, p_comprobar: true });
    await borrarArchivos(archivos);
    // 2. Borra y anonimiza en una sola transacción.
    await rpc("eliminar_cuenta", { p_usuario: id, p_comprobar: false });
    return json({ eliminada: true });
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
