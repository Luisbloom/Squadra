// Borrados del super admin que incluyen archivos de Storage: eliminar una
// cuenta ajena o una temporada entera. Primero se pide permiso con la sesión
// de quien llama (admin_comprobar_*: es super admin y el borrado es posible);
// solo entonces se borran los archivos y la base de datos con la clave de
// servicio, y la acción queda en el registro.
import {
  type Archivo,
  borrarArchivos,
  cors,
  ErrorBase,
  json,
  quienLlama,
  rpc,
} from "../_compartido/servidor.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (peticion) => {
  if (peticion.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const llamada = await quienLlama(peticion);
    const { accion, id } = await peticion.json().catch(() => ({}));
    if (typeof id !== "string" || !UUID.test(id)) throw new ErrorBase("Petición no válida.", 400);

    if (accion === "eliminar_usuario") {
      const nombre = await rpc<string>("admin_comprobar_eliminar_usuario", { p_usuario: id }, llamada);
      const archivos = await rpc<Archivo[]>("eliminar_cuenta", { p_usuario: id, p_comprobar: true });
      await borrarArchivos(archivos, "No se pudo eliminar la cuenta. Vuelve a intentarlo.");
      await rpc("eliminar_cuenta", { p_usuario: id, p_comprobar: false });
      await rpc("registrar_accion_admin", {
        p_admin: llamada.id, p_accion: "Eliminar cuenta", p_objetivo: nombre, p_detalle: null,
      });
      return json({ eliminada: true });
    }

    if (accion === "eliminar_temporada") {
      const nombre = await rpc<string>("admin_comprobar_eliminar_temporada", { p_temporada: id }, llamada);
      const archivos = await rpc<Archivo[]>("admin_eliminar_temporada", { p_temporada: id, p_comprobar: true });
      await borrarArchivos(archivos, "No se pudo eliminar la temporada. Vuelve a intentarlo.");
      await rpc("admin_eliminar_temporada", { p_temporada: id, p_comprobar: false });
      await rpc("registrar_accion_admin", {
        p_admin: llamada.id, p_accion: "Eliminar temporada", p_objetivo: nombre,
        p_detalle: `${archivos.length} documentos borrados`,
      });
      return json({ eliminada: true });
    }

    throw new ErrorBase("Acción no válida.", 400);
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
