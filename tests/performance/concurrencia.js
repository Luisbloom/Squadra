// Concurrencia: todo un equipo pulsa «Voy» a la vez (y dos veces) en el mismo
// partido con 14 plazas. Después se comprueban las reglas en la base de datos.
// k6 run -e SUPABASE_URL=… -e ANON_KEY=… -e JWT_SECRET=… -e EQUIPO=1 -e POR_EQUIPO=16 concurrencia.js
import http from "k6/http";
import crypto from "k6/crypto";
import encoding from "k6/encoding";
import { check } from "k6";

const URL_BASE = __ENV.SUPABASE_URL || "http://127.0.0.1:55321";
if (!/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(URL_BASE)) throw new Error("Solo local.");
const ANON = __ENV.ANON_KEY, SECRETO = __ENV.JWT_SECRET;
const EQUIPO = Number(__ENV.EQUIPO || 1), POR = Number(__ENV.POR_EQUIPO || 16);
const RONDAS = Number(__ENV.RONDAS || 5);

export const options = {
  scenarios: { a_la_vez: { executor: "per-vu-iterations", vus: POR, iterations: RONDAS, maxDuration: "2m" } },
  thresholds: { checks: ["rate==1"], http_req_failed: ["rate==0"] },
};

function idUsuario(n) {
  const h = crypto.md5("carga-" + n, "hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}
function jwt(sub) {
  const b = (o) => encoding.b64encode(JSON.stringify(o), "rawurl");
  const ahora = Math.floor(Date.now() / 1000);
  const c = b({ alg: "HS256", typ: "JWT" }) + "." + b({ sub, role: "authenticated", aud: "authenticated", iat: ahora, exp: ahora + 3600 });
  return c + "." + crypto.hmac("sha256", SECRETO, c, "base64rawurl");
}
const params = (t) => ({ headers: { apikey: ANON, Authorization: `Bearer ${t}`, "Content-Type": "application/json" } });
const dueno = () => jwt(idUsuario(EQUIPO * POR + 1));
const rpc = (fn, cuerpo, t) => http.post(`${URL_BASE}/rest/v1/rpc/${fn}`, JSON.stringify(cuerpo), params(t));

export function setup() {
  const t = dueno();
  const temporada = http.get(`${URL_BASE}/rest/v1/temporadas?select=id&nombre=eq.Carga%20${EQUIPO}`, params(t)).json()[0].id;
  const partidos = [];
  for (let r = 0; r < RONDAS; r++) {
    const id = crypto.md5(`partido-concurrencia-${Date.now()}-${r}`, "hex").replace(/^(.{8})(.{4}).(.{3}).(.{3})(.{12}).*/, "$1-$2-4$3-a$4-$5");
    const res = rpc("guardar_actividad", { p_temporada: temporada, p_id: id, p_editar: false, p_titulo: `Final ${r}`,
      p_fecha: "2027-03-01", p_hora_inicio: "18:00", p_hora_fin: "19:30", p_categoria: "partido", p_pabellon: null,
      p_direccion: null, p_hora_convocatoria: null, p_notas: null, p_notas_equipamiento: null }, t);
    if (res.status !== 200) throw new Error("No se pudo crear el partido: " + res.body);
    partidos.push(id);
  }
  return { temporada, partidos };
}

export default function (d) {
  const yo = jwt(idUsuario(EQUIPO * POR + __VU));
  const cuerpo = JSON.stringify({ p_temporada: d.temporada, p_actividad: d.partidos[__ITER], p_valor: true, p_convocado: null, p_sustituye: null });
  // Doble toque: dos peticiones idénticas en paralelo del mismo usuario.
  const [a, b] = http.batch([
    ["POST", `${URL_BASE}/rest/v1/rpc/cambiar_participacion`, cuerpo, params(yo)],
    ["POST", `${URL_BASE}/rest/v1/rpc/cambiar_participacion`, cuerpo, params(yo)],
  ]);
  check(null, { "las dos pulsaciones responden 2xx": () => a.status < 300 && b.status < 300 });
}

export function teardown(d) {
  const t = dueno();
  for (const partido of d.partidos) {
    const filas = http.get(`${URL_BASE}/rest/v1/asistencias?select=usuario_id,asiste,convocado,espera&actividad_id=eq.${partido}`, params(t)).json();
    const convocados = filas.filter((f) => f.convocado);
    const espera = filas.filter((f) => f.espera !== null).map((f) => f.espera).sort((x, y) => x - y);
    check(filas, {
      "una fila por jugador (sin duplicados)": () => new Set(filas.map((f) => f.usuario_id)).size === filas.length,
      "todos los que pulsaron constan con Voy": () => filas.filter((f) => f.asiste === true).length === POR,
      "como mucho 14 convocados": () => convocados.length <= 14,
      "plazas llenas si hay gente": () => convocados.length === Math.min(14, POR),
      "nadie convocado y en espera a la vez": () => convocados.every((f) => f.espera === null),
      "lista de espera sin huecos ni repetidos": () => espera.every((v, i) => v === espera[0] + i),
      "convocados + espera = todos": () => convocados.length + espera.length === POR,
    });
  }
}
