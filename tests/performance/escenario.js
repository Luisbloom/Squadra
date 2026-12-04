// Carga realista contra el Supabase LOCAL (se niega a apuntar a otro sitio).
// k6 run -e NIVEL=humo|carga|pico|aguante -e VUS=100 escenario.js
// Variables: SUPABASE_URL, ANON_KEY, JWT_SECRET (las de «supabase status -o env»),
// USUARIOS y POR_EQUIPO (las mismas que en semilla.sql).
import http from "k6/http";
import crypto from "k6/crypto";
import encoding from "k6/encoding";
import { check, sleep } from "k6";
import { Counter } from "k6/metrics";

const URL_BASE = __ENV.SUPABASE_URL || "http://127.0.0.1:55321";
if (!/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(URL_BASE)) {
  throw new Error("Solo contra el Supabase local: " + URL_BASE);
}
const ANON = __ENV.ANON_KEY, SECRETO = __ENV.JWT_SECRET;
const USUARIOS = Number(__ENV.USUARIOS || 1000), POR_EQUIPO = Number(__ENV.POR_EQUIPO || 16);
const VUS = Number(__ENV.VUS || 50);
const PERFILES = JSON.parse(open("./perfiles.json")).perfiles;
const accesoIndebido = new Counter("acceso_indebido");
const rechazoLegitimo = new Counter("rechazo_legitimo");

const niveles = {
  humo: { executor: "constant-vus", vus: 1, duration: "30s" },
  carga: { executor: "ramping-vus", startVUs: 0, stages: [
    { duration: "30s", target: VUS }, { duration: "2m", target: VUS }, { duration: "20s", target: 0 }] },
  pico: { executor: "ramping-vus", startVUs: 0, stages: [
    { duration: "20s", target: Math.ceil(VUS / 10) }, { duration: "5s", target: VUS },
    { duration: "1m", target: VUS }, { duration: "10s", target: Math.ceil(VUS / 10) },
    { duration: "30s", target: Math.ceil(VUS / 10) }] },
  aguante: { executor: "constant-vus", vus: VUS, duration: __ENV.DURACION || "15m" },
  // Sin pausas humanas: sube iteraciones por segundo hasta romper (VUS = iteraciones/s máx.).
  estres: { executor: "ramping-arrival-rate", startRate: 10, timeUnit: "1s", preAllocatedVUs: 200,
    maxVUs: 2000, stages: [{ duration: "1m", target: Math.ceil(VUS / 4) }, { duration: "1m", target: Math.ceil(VUS / 2) },
      { duration: "1m", target: VUS }, { duration: "30s", target: VUS }] },
};
const SIN_PAUSA = __ENV.NIVEL === "estres";
export const options = {
  scenarios: { uso: niveles[__ENV.NIVEL || "humo"] },
  thresholds: {
    http_req_failed: ["rate<0.01"],
    "http_req_duration{tipo:lectura}": ["p(95)<500", "p(99)<1500"],
    "http_req_duration{tipo:escritura}": ["p(95)<800", "p(99)<2000"],
    checks: ["rate>0.99"],
    acceso_indebido: ["count==0"],
  },
  summaryTrendStats: ["avg", "med", "p(90)", "p(95)", "p(99)", "max"],
};

// Mismo id que semilla.sql: md5('carga-N') leído como uuid.
function idUsuario(n) {
  const h = crypto.md5("carga-" + n, "hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}
function jwt(sub) {
  const b = (o) => encoding.b64encode(JSON.stringify(o), "rawurl");
  const ahora = Math.floor(Date.now() / 1000);
  const cuerpo = b({ alg: "HS256", typ: "JWT" }) + "." +
    b({ sub, role: "authenticated", aud: "authenticated", iat: ahora, exp: ahora + 3600 });
  return cuerpo + "." + crypto.hmac("sha256", SECRETO, cuerpo, "base64rawurl");
}
function azar(semilla) { // reproducible por VU e iteración
  let x = semilla >>> 0;
  return () => ((x = (x * 1664525 + 1013904223) >>> 0) / 4294967296);
}

const cabeceras = (token, extra = {}) => ({
  headers: { apikey: ANON, Authorization: `Bearer ${token}`, "Content-Type": "application/json", ...extra },
});
function anotar(res, nombre) {
  if (__ENV.DEPURAR && res.status >= 400) console.warn(`${nombre} ${res.status} ${String(res.body).slice(0, 140)}`);
  return res;
}
const get = (ruta, token, nombre, extra) => anotar(
  http.get(`${URL_BASE}${ruta}`, { ...cabeceras(token, extra), tags: { tipo: "lectura", nombre } }), nombre);
// esperado: códigos que son un rechazo legítimo (no cuentan en http_req_failed).
const rpc = (fn, cuerpo, token, tipo = "escritura", esperado) => anotar(
  http.post(`${URL_BASE}/rest/v1/rpc/${fn}`, JSON.stringify(cuerpo), { ...cabeceras(token), tags: { tipo, nombre: fn },
    ...(esperado ? { responseCallback: http.expectedStatuses(esperado) } : {}) }), fn);

const SELECT_AGENDA = "id,autor_id,titulo,fecha,hora_inicio,hora_fin,categoria,pabellon,direccion,hora_convocatoria,notas,notas_equipamiento,lista_convocados,lista_espera,titulares_partido,acta_partido,mvp_partido,mi_voto_mvp,asistencias(usuario_id,asiste)";

export function setup() {
  // Temporada del equipo 0, para los intentos de acceso indebido.
  const r = get(`/rest/v1/temporadas?select=id&nombre=eq.Carga%200`, jwt(idUsuario(1)), "setup");
  const filas = r.json();
  if (r.status !== 200 || !filas.length) throw new Error("Sin datos: ejecuta semilla.sql antes.");
  return { ajena: filas[0].id };
}

export default function (datos) {
  const r = azar(__VU * 7919 + __ITER);
  const n = 1 + ((__VU * 31 + __ITER * 17) % USUARIOS);
  const yo = idUsuario(n), token = jwt(yo);
  let suma = 0, perfil = PERFILES[0];
  const tirada = r();
  for (const p of PERFILES) { suma += p.peso; if (tirada < suma) { perfil = p; break; } }
  const quiere = (accion) => r() < (perfil.acciones[accion] || 0);
  const pausa = () => SIN_PAUSA || sleep(perfil.pausa[0] + r() * (perfil.pausa[1] - perfil.pausa[0]));

  // Abrir la app: mis temporadas (misma consulta que servicio_temporadas.dart).
  const lista = get(`/rest/v1/temporadas?select=id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin,descripcion,archivada_el,escudo,miembros!inner(cargo)&miembros.usuario_id=eq.${yo}`, token, "mis_temporadas");
  check(lista, { "mis temporadas 200": (x) => x.status === 200 });
  const temporadas = lista.status === 200 ? lista.json() : [];

  if (perfil.tipo === "curioso_sin_permiso") {
    if (n <= POR_EQUIPO) return; // es del equipo 0: no sería ajena
    const leida = get(`/rest/v1/actividades?select=id&temporada_id=eq.${datos.ajena}`, token, "agenda_ajena");
    const fugas = leida.status === 200 ? leida.json().length : 0;
    if (fugas > 0) accesoIndebido.add(fugas);
    check(leida, { "RLS: agenda ajena vacía": () => fugas === 0 });
    if (quiere("escribir_temporada_ajena")) {
      const w = rpc("guardar_actividad", { p_temporada: datos.ajena, p_id: uuid(r),
        p_editar: false, p_titulo: "intruso", p_fecha: "2026-12-20", p_hora_inicio: "20:00", p_hora_fin: "21:00",
        p_categoria: "entrenamiento", p_pabellon: null, p_direccion: null, p_hora_convocatoria: null, p_notas: null,
        p_notas_equipamiento: null }, token, "escritura", 403);
      if (w.status < 300) accesoIndebido.add(1); else rechazoLegitimo.add(1);
      check(w, { "RLS: escritura ajena rechazada (403)": (x) => x.status === 403 });
    }
    pausa();
    return;
  }
  if (!temporadas.length) return;
  const t = temporadas[0].id;
  pausa();

  const agenda = get(`/rest/v1/actividades?select=${SELECT_AGENDA}&temporada_id=eq.${t}&order=fecha.asc,hora_inicio.asc,id.asc&offset=0&limit=100`, token, "agenda");
  check(agenda, { "agenda 200": (x) => x.status === 200 });
  const acts = agenda.status === 200 ? agenda.json() : [];
  get(`/rest/v1/miembros?select=usuario_id,cargo,posicion,dorsal,puesto,perfiles!inner(nombre_visible,foto_revision)&temporada_id=eq.${t}&order=incorporado_el.asc`, token, "plantilla");

  if (acts.length && quiere("responder_asistencia")) {
    pausa();
    const a = acts[Math.floor(r() * acts.length)];
    const cuerpo = { p_temporada: t, p_actividad: a.id, p_valor: r() < .7, p_convocado: null, p_sustituye: null };
    const veces = quiere("doble_toque") ? 2 : 1; // doble pulsación humana
    for (let i = 0; i < veces; i++) {
      const res = rpc("cambiar_participacion", cuerpo, token);
      check(res, { "responder asistencia 2xx": (x) => x.status >= 200 && x.status < 300 });
    }
  }
  if (quiere("ver_carta")) rpc("estadisticas_carta", { p_temporada: t }, token, "lectura");
  if (quiere("ver_caja")) rpc("resumen_caja", { p_temporada: t }, token, "lectura");
  if (quiere("crear_actividad") && temporadas[0].miembros[0].cargo !== "jugador") {
    const res = rpc("guardar_actividad", { p_temporada: t, p_id: uuid(r), p_editar: false, p_titulo: "Entreno extra",
      p_fecha: "2027-01-15", p_hora_inicio: "19:00", p_hora_fin: "20:30", p_categoria: "entrenamiento",
      p_pabellon: null, p_direccion: null, p_hora_convocatoria: null, p_notas: null, p_notas_equipamiento: null }, token);
    check(res, { "crear actividad 2xx": (x) => x.status >= 200 && x.status < 300 });
  }
  pausa();
}

function uuid(r) {
  const h = () => Math.floor(r() * 16).toString(16);
  const s = (k) => Array.from({ length: k }, h).join("");
  return `${s(8)}-${s(4)}-4${s(3)}-a${s(3)}-${s(12)}`;
}
