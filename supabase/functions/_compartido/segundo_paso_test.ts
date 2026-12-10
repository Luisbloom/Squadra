import { cargaToken } from "./segundo_paso.ts";

const token = (carga: unknown) =>
  `x.${btoa(JSON.stringify(carga)).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_")}.y`;

Deno.test("lee la sesión y el nivel del token, y nada si está roto", () => {
  const { session_id, aal } = cargaToken(token({ aal: "aal2", session_id: "s-1" }));
  if (session_id !== "s-1" || aal !== "aal2") throw new Error("no leyó la carga");
  if (Object.keys(cargaToken("roto")).length) throw new Error("inventó datos de un token roto");
  if (cargaToken(token({ aal: 2, session_id: {} })).aal !== undefined) throw new Error("aceptó tipos raros");
});
