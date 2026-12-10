// Eliminar la cuenta de quien llama (derecho de supresión del RGPD). La base de
// datos decide qué se borra y qué se anonimiza; aquí se borran antes los
// archivos con la API de Storage, porque borrarlos por SQL dejaría los bytes.
import { type Archivo, borrarArchivos, cors, ErrorBase, json, quienLlama, rpc } from "../_compartido/servidor.ts";

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const { id } = await quienLlama(peticion);
    // 1. Comprueba (¿hay que ceder el cargo?) y dice qué archivos borrar.
    const archivos = await rpc<Archivo[]>("eliminar_cuenta", { p_usuario: id, p_comprobar: true });
    await borrarArchivos(archivos, "No se pudo eliminar la cuenta. Vuelve a intentarlo.");
    // 2. Borra y anonimiza en una sola transacción.
    await rpc("eliminar_cuenta", { p_usuario: id, p_comprobar: false });
    return json({ eliminada: true });
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
