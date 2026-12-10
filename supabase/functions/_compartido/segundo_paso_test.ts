import { faltaSegundoPaso } from "./segundo_paso.ts";

const token = (aal: string) =>
  `x.${btoa(JSON.stringify({ aal, sub: "u" })).replace(/=+$/, "")}.y`;

Deno.test("con una app de verificación activa, la contraseña sola no basta", () => {
  const verificada = [{ status: "verified" }];
  if (!faltaSegundoPaso(token("aal1"), verificada)) throw new Error("aceptó aal1");
  if (faltaSegundoPaso(token("aal2"), verificada)) throw new Error("rechazó aal2");
  if (!faltaSegundoPaso("roto", verificada)) throw new Error("aceptó un token ilegible");
  if (faltaSegundoPaso(token("aal1"), [])) throw new Error("exigió código sin app");
  if (faltaSegundoPaso(token("aal1"), [{ status: "unverified" }])) throw new Error("contó una app sin verificar");
  if (faltaSegundoPaso(token("aal1"), undefined)) throw new Error("falló sin lista de factores");
});
