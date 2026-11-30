// Espera a que el Realtime local acepte de verdad suscripciones a cambios de
// la base de datos. Recién arrancado, la primera suscripción conecta el
// proyecto a PostgreSQL y se pierde; las pruebas en directo fallarían.
// Uso: node scripts/calentar-realtime.mjs <URL_API> <CLAVE_PUBLICA>
const [, , api, clave] = process.argv;
if (!api || !clave) {
  console.error("Uso: node scripts/calentar-realtime.mjs <URL_API> <CLAVE_PUBLICA>");
  process.exit(2);
}
const url = `${api.replace(/^http/, "ws")}/realtime/v1/websocket?apikey=${clave}&vsn=1.0.0`;

function intento() {
  return new Promise((resolver) => {
    const ws = new WebSocket(url);
    const fin = (ok) => {
      clearTimeout(reloj);
      try { ws.close(); } catch { /* ya cerrado */ }
      resolver(ok);
    };
    const reloj = setTimeout(() => fin(false), 8000);
    ws.onerror = () => fin(false);
    ws.onopen = () => ws.send(JSON.stringify({
      topic: "realtime:calentar",
      event: "phx_join",
      ref: "1",
      payload: {
        config: { postgres_changes: [{ event: "*", schema: "public", table: "temporadas" }] },
        access_token: clave,
      },
    }));
    ws.onmessage = ({ data }) => {
      const m = JSON.parse(data);
      // Realtime confirma con un mensaje de sistema cuando la suscripción a
      // PostgreSQL ya está activa; una respuesta de error obliga a reintentar.
      if (m.event === "system" && m.payload?.extension === "postgres_changes") {
        fin(m.payload.status === "ok");
      }
      if (m.event === "phx_reply" && m.payload?.status === "error") fin(false);
    };
  });
}

const limite = Date.now() + 120_000;
while (Date.now() < limite) {
  if (await intento()) {
    console.log("Realtime local listo.");
    process.exit(0);
  }
  await new Promise((r) => setTimeout(r, 3000));
}
console.error("Realtime local no aceptó suscripciones en 2 minutos.");
process.exit(1);
