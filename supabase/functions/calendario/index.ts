// Calendario suscribible (.ics) de la agenda de una temporada. Se despliega sin
// JWT porque Google Calendar y el iPhone no envían sesión: el acceso lo da el
// token largo y aleatorio del enlace, que cada miembro puede cambiar.
import { rpc } from "../_compartido/servidor.ts";
import { type AgendaIcs, generarIcs } from "./ics.ts";

Deno.serve(async (peticion) => {
  if (peticion.method !== "GET" && peticion.method !== "HEAD") {
    return new Response("Método no permitido.", { status: 405 });
  }
  const token = new URL(peticion.url).searchParams.get("t") ?? "";
  if (!/^[0-9a-f]{64}$/.test(token)) {
    return new Response("Enlace no válido.", { status: 404 });
  }
  let agenda: AgendaIcs | null;
  try {
    agenda = await rpc<AgendaIcs | null>("agenda_por_token", { p_token: token });
  } catch {
    return new Response("No se pudo leer la agenda.", { status: 503 });
  }
  if (!agenda) return new Response("Enlace no válido.", { status: 404 });
  return new Response(generarIcs(agenda), {
    headers: {
      "Content-Type": "text/calendar; charset=utf-8",
      "Content-Disposition": 'inline; filename="squadra.ics"',
      "Cache-Control": "private, max-age=900",
    },
  });
});
