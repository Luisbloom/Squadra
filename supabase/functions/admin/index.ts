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

    if (accion !== "eliminar_usuario" && accion !== "eliminar_temporada") {
      throw new ErrorBase("Acción no válida.", 400);
    }
    const usuario = accion === "eliminar_usuario";
    const destino = usuario ? { p_usuario: id } : { p_temporada: id };
    let nombre: string;
    try {
      nombre = await rpc<string>(`admin_comprobar_${accion}`, destino, llamada);
    } catch (error) {
      if (error instanceof ErrorBase && error.message === "Confirma de nuevo el código de tu app de verificación.") {
        return json({ codigo: "verificacion_admin_caducada", error: error.message }, 403);
      }
      throw error;
    }

    // Auth y la comprobación anterior ya han validado este token.
    const carga = llamada.token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    const sesion = JSON.parse(atob(carga)).session_id;
    if (typeof sesion !== "string" || !UUID.test(sesion)) throw new ErrorBase("Sesión no válida.", 403);
    const archivos = await rpc<Archivo[]>(usuario ? "eliminar_cuenta" : "admin_eliminar_temporada", {
      ...destino, p_comprobar: true,
    });
    await borrarArchivos(archivos, usuario
      ? "No se pudo eliminar la cuenta. Vuelve a intentarlo."
      : "No se pudo eliminar la temporada. Vuelve a intentarlo.");
    await rpc("admin_finalizar_borrado", {
      p_admin: llamada.id, p_sesion: sesion, p_accion: accion, p_id: id,
      p_nombre: nombre, p_archivos: archivos.length,
    });
    return json({ eliminada: true });
  } catch (error) {
    const estado = error instanceof ErrorBase ? error.estado : 500;
    if (estado === 500) console.error(error);
    return json({ error: (error as Error).message }, estado);
  }
});
