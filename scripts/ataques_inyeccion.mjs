// Batería de ataques de inyección contra la API de la demo LOCAL de Squadra.
// Uso (con la demo local en marcha y `supabase functions serve`):
//   node scripts/ataques_inyeccion.mjs .dart_tool/demo-local/chrome.json .dart_tool/demo-local/cuentas_prueba.json
// Se niega a ejecutarse contra algo que no sea localhost.
import { readFileSync } from "node:fs";
import { execSync } from "node:child_process";

const [cfgPath, cuentasPath] = process.argv.slice(2);
const cfg = JSON.parse(readFileSync(cfgPath, "utf8"));
const cuentas = JSON.parse(readFileSync(cuentasPath, "utf8"));
const URL = cfg.SUPABASE_URL, KEY = cfg.SUPABASE_PUBLISHABLE_KEY;
if (!/^http:\/\/(127\.0\.0\.1|localhost)/.test(URL)) throw new Error("Solo contra la demo local");

const sql = (q) => execSync("docker exec -i supabase_db_squadra-demo-local psql -U postgres -d postgres -At",
  { input: q, env: { ...process.env, MSYS_NO_PATHCONV: "1" } }).toString().trim();
const huella = () => sql(`select count(*) from pg_class where relnamespace in ('public'::regnamespace,'privado'::regnamespace) and relkind='r';
  select string_agg(n::text, ',') from (select count(*) n from public.temporadas union all select count(*) from public.perfiles union all select count(*) from public.pagos union all select count(*) from auth.users) x;`);

async function pedir(ruta, { token, metodo = "GET", cuerpo, cabeceras = {} } = {}) {
  const r = await fetch(URL + ruta, {
    method: metodo,
    headers: { apikey: KEY, Authorization: `Bearer ${token ?? KEY}`, "Content-Type": "application/json", ...cabeceras },
    body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo),
  });
  const texto = await r.text();
  let datos; try { datos = JSON.parse(texto); } catch { datos = texto; }
  return { estado: r.status, datos };
}
const entrar = async (correo) => (await pedir("/auth/v1/token?grant_type=password",
  { metodo: "POST", cuerpo: { email: correo, password: cuentas.clave } })).datos;

let fallos = 0, total = 0;
const ver = (ok, texto, r) => {
  total++;
  console.log(`${ok ? "OK   " : "FALLO"} ${texto}${ok ? "" : "  -> " + JSON.stringify(r).slice(0, 200)}`);
  if (!ok) fallos++;
};
const vacioODenegado = (r) => r.estado >= 400 || (Array.isArray(r.datos) && r.datos.length === 0);

const antes = huella();
const sesion = await entrar(cuentas.prueba.jugador);
const yo = sesion.user.id, token = sesion.access_token;
const visibles = (await pedir("/rest/v1/temporadas?select=id", { token })).datos.length;

// 1. Sin sesión (solo la clave pública) no se lee ni se escribe nada.
for (const t of ["temporadas", "perfiles", "miembros", "pagos", "gastos", "actividades", "invitaciones"]) {
  ver(vacioODenegado(await pedir(`/rest/v1/${t}?select=*`)), `sin sesión no se lee ${t}`);
}
ver((await pedir("/rest/v1/temporadas", { metodo: "POST", cuerpo: { nombre: "x" } })).estado >= 400, "sin sesión no se inserta");

// 2. Inyección clásica en filtros: se trata como texto literal.
const cargas = ["' or 1=1--", "'; drop table public.temporadas; --", "x') or ('1'='1", "1; select pg_sleep(5)",
  "%27%20or%201%3D1--", "\\'; truncate public.pagos cascade; --", "') union select * from auth.users --"];
for (const c of cargas) {
  const inicio = Date.now();
  const r = await pedir(`/rest/v1/temporadas?select=id&nombre=eq.${encodeURIComponent(c)}`, { token });
  ver(vacioODenegado(r) && Date.now() - inicio < 3000, `filtro con ${JSON.stringify(c)} no devuelve ni ejecuta nada`, r);
}

// 3. Operadores de PostgREST para saltarse la RLS: solo se ve lo propio.
for (const q of ["or=(id.not.is.null,nombre.like.*)", "id=not.is.null", "nombre=like.*", "limit=100000"]) {
  const r = await pedir(`/rest/v1/temporadas?select=id&${q}`, { token });
  ver(Array.isArray(r.datos) && r.datos.length <= visibles, `«${q}» no muestra temporadas ajenas`, r);
}

// 4. Sintaxis maliciosa en select, order y columnas: error, no ejecución.
for (const q of ["select=id,(select 1)", "select=*;drop table public.temporadas", "order=nombre;drop table public.temporadas",
  "select=id&order=(select 1)", "select=pg_sleep(5)", "select=id,auth.users(*)", "select=*,usuarios:auth.users(*)"]) {
  const r = await pedir(`/rest/v1/temporadas?${q}`, { token });
  ver(r.estado >= 400 || (Array.isArray(r.datos) && !JSON.stringify(r.datos).includes("encrypted_password")), `«${q}» rechazado`, r);
}

// 5. Otros esquemas y funciones internas por la API: cerrados.
for (const esquema of ["privado", "auth", "storage", "pg_catalog", "information_schema"]) {
  const r = await pedir("/rest/v1/superadmins?select=*", { token, cabeceras: { "Accept-Profile": esquema } });
  ver(r.estado >= 400, `esquema ${esquema} no accesible`, r);
}
for (const f of ["pg_sleep", "pg_read_file", "query_to_xml", "dblink", "lo_import", "eliminar_cuenta", "admin_eliminar_temporada",
  "registrar_accion_admin", "agenda_por_token", "reservar_push"]) {
  const r = await pedir(`/rest/v1/rpc/${f}`, { token, metodo: "POST", cuerpo: {} });
  ver(r.estado >= 400, `función ${f} no ejecutable por un usuario`, r);
}
ver((await pedir("/rest/v1/rpc/eliminar_cuenta", { token, metodo: "POST", cabeceras: { "Content-Profile": "privado" },
  cuerpo: { p_usuario: yo, p_comprobar: false } })).estado >= 400, "función de privado vía Content-Profile cerrada");

// 6. Escritura: la carga se guarda como texto y no se ejecuta; solo en lo propio.
const nombre = "Robert'); DROP TABLE public.temporadas;--";
let r = await pedir(`/rest/v1/perfiles?id=eq.${yo}`, { token, metodo: "PATCH", cuerpo: { nombre_visible: nombre }, cabeceras: { Prefer: "return=representation" } });
ver(r.estado === 200 && r.datos[0]?.nombre_visible === nombre, "el nombre con SQL se guarda como texto", r);
r = await pedir(`/rest/v1/perfiles?id=neq.${yo}`, { token, metodo: "PATCH", cuerpo: { nombre_visible: "Hackeado" }, cabeceras: { Prefer: "return=representation" } });
ver(vacioODenegado(r), "no se cambia el nombre de otros", r);
r = await pedir(`/rest/v1/perfiles?id=eq.${yo}`, { token, metodo: "PATCH", cuerpo: { id: "00000000-0000-4000-8000-000000000000" } });
ver(r.estado >= 400, "no se cambia una columna protegida (id)", r);
for (const t of ["temporadas", "miembros", "pagos"]) {
  r = await pedir(`/rest/v1/${t}?id=not.is.null`, { token, metodo: "DELETE" });
  ver(r.estado >= 400 || vacioODenegado(r), `DELETE masivo en ${t} rechazado`, r);
  r = await pedir(`/rest/v1/${t}?id=not.is.null`, { token, metodo: "PATCH", cuerpo: { creado_el: "2000-01-01" } });
  ver(r.estado >= 400 || vacioODenegado(r), `UPDATE masivo en ${t} rechazado`, r);
}
r = await pedir("/rest/v1/miembros", { token, metodo: "POST", cuerpo: { temporada_id: cfg.AGENDA_TEMPORADA_ID, usuario_id: yo, cargo: "responsable" } });
ver(r.estado >= 400, "no se autoasciende a responsable insertando en miembros", r);

// 7. Parámetros de funciones con SQL: el tipo o la validación los frena.
r = await pedir("/rest/v1/rpc/admin_comprobar_eliminar_usuario", { token, metodo: "POST", cuerpo: { p_usuario: "x'; drop table public.temporadas; --" } });
ver(r.estado >= 400, "uuid con SQL rechazado", r);
r = await pedir("/rest/v1/rpc/admin_usuarios", { token, metodo: "POST", cuerpo: {} });
ver(r.estado >= 400, "un usuario normal no entra al panel", r);
r = await pedir("/functions/v1/admin", { token, metodo: "POST", cuerpo: { accion: "eliminar_usuario", id: "' or 1=1--" } });
ver(r.estado === 400, "Edge Function admin valida el id", r);

// 8. Token manipulado: el panel se niega.
const [cab, cuerpoJwt] = token.split(".");
const falso = JSON.parse(Buffer.from(cuerpoJwt, "base64url"));
falso.role = "service_role"; falso.aal = "aal2";
r = await pedir("/rest/v1/rpc/admin_usuarios", { token: `${cab}.${Buffer.from(JSON.stringify(falso)).toString("base64url")}.firma`, metodo: "POST", cuerpo: {} });
ver(r.estado === 401, "token falsificado (service_role, aal2) rechazado", r);
r = await pedir("/rest/v1/temporadas?select=id", { token: "eyJhbGciOiJub25lIn0.eyJyb2xlIjoic2VydmljZV9yb2xlIn0." });
ver(r.estado === 401, "token sin firma (alg none) rechazado", r);

// Limpieza y comprobación de que nada se ha roto.
await pedir(`/rest/v1/perfiles?id=eq.${yo}`, { token, metodo: "PATCH", cuerpo: { nombre_visible: sesion.user.user_metadata?.nombre_visible ?? "Jugador" } });
const despues = huella();
ver(antes === despues, `la base de datos sigue intacta (tablas y recuentos: ${despues.replace("\n", " | ")})`);
console.log(`\n${total - fallos}/${total} ataques frenados`);
process.exit(fallos ? 1 : 0);
