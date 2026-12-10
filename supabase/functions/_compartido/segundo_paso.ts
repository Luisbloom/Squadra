/// Lee la carga de un token que Auth ya ha validado. Si no se puede leer,
/// devuelve campos vacíos: la base de datos tratará la sesión como sin verificar.
export function cargaToken(token: string): { session_id?: string; aal?: string } {
  try {
    const carga = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    const { session_id, aal } = JSON.parse(atob(carga));
    return {
      session_id: typeof session_id === "string" ? session_id : undefined,
      aal: typeof aal === "string" ? aal : undefined,
    };
  } catch {
    return {};
  }
}
