/// Con una app de verificación activada, la contraseña sola (aal1) no basta.
/// El token ya lo ha validado Auth; aquí solo se lee su nivel.
export function faltaSegundoPaso(token: string, factores: unknown): boolean {
  const verificada = Array.isArray(factores) &&
    factores.some((f) => f?.status === "verified");
  if (!verificada) return false;
  try {
    const carga = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    return JSON.parse(atob(carga)).aal !== "aal2";
  } catch {
    return true;
  }
}
