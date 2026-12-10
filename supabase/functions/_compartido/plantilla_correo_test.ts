import { plantillaCorreo } from "./plantilla_correo.ts";

Deno.test("la invitación destaca el código corto y el botón lleva a unirse", () => {
  const html = plantillaCorreo(
    "Ana te invita a Leones",
    "Ana te ha invitado.\n\nPulsa «Unirme al equipo» o escribe el código:\n\nK7QM-2XPA\n\nCaduca el 17/12/2026.",
    "invitacion",
  );
  if (!html.includes('href="https://squadra.lmpablos.com/#/unirse/K7QM-2XPA"')) throw new Error("enlace");
  if (!html.includes("font-size:30px")) throw new Error("código destacado");
  if (!html.includes(">Unirme al equipo<")) throw new Error("botón");
});

Deno.test("los demás correos siguen llevando a la portada", () => {
  const html = plantillaCorreo("Nueva cuota en Leones: Ficha", "Texto", "cuota");
  if (!html.includes('href="https://squadra.lmpablos.com/"')) throw new Error("enlace");
});
