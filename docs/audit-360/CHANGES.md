# Cambios

Todos están en la rama `auditoria-360`. **Están en producción** (migraciones, `pagar-con-tarjeta` y web) desde el 2026-12-03. La APK con estos cambios se generó el 2026-12-04. Las correcciones posteriores (H-11, H-13, H-14 y el resto de H-12) están en [FINDINGS.md](FINDINGS.md).

| Archivo | Cambio | Hallazgo |
|---|---|---|
| `supabase/migrations/20261204090000_limites_e_indices.sql` (nuevo) | 3 índices de claves ajenas. Límites de 5 temporadas al día por cuenta y 40 invitaciones al día por temporada. `crear_temporada` con `p_id` opcional e idempotente. 4 envoltorios de la agenda sin `SET search_path` | H-03, H-04, H-05, H-07 |
| `supabase/migrations/20261204100000_rls_por_conjunto.sql` (nuevo) | `privado.mis_temporadas(roles)` y 15 políticas reescritas con las mismas condiciones | H-21 |
| `supabase/functions/pagar-con-tarjeta/index.ts` | `vuelta()` solo acepta la web de Squadra o localhost, y se exporta para probarla | H-08 |
| `web/_headers` (nuevo) | `X-Frame-Options`, `frame-ancestors` y HSTS para Cloudflare Pages | H-06 |
| `lib/temporadas/servicio_temporadas.dart`, `formulario_temporada.dart` | El formulario genera el id una vez y el servicio lo manda. Se traducen los mensajes de límite | H-07, H-03 |
| `lib/equipo/servicio_equipo.dart` | Se traduce el mensaje de límite de invitaciones | H-03 |
| `lib/cuenta/avisos_push.dart` | Se sigue la renovación del token FCM también cuando los avisos se activaron en otra sesión | H-09 |
| `lib/cuenta/pantalla_mi_cuenta.dart` | No se ofrece compartir el póster si fallaron las estadísticas | H-10 |
| `supabase/migrations/20261204110000_agenda_por_actividad.sql` (nuevo) | `temporadas.ultima_actividad`: cada cambio de la agenda dice qué actividad cambió | H-12 |
| `lib/agenda/servicio_agenda.dart` | `EventoAgenda.actividad(id)` si no falta ningún aviso; `listar(solo:)`; `conCambios()` para fusionar | H-12 |
| `lib/agenda/panel_agenda.dart`, `lib/temporadas/portada_temporada.dart`, `lib/equipo/panel_equipo.dart` | Releen solo la actividad cambiada, por la misma cola que la recarga completa | H-12 |
| `test/agenda/*`, `test/supabase/recorrido_real_test.dart` | Cambio suelto, borrado, aviso duplicado y salto de revisión; eventos reales por actividad | H-12 |
| `test/supabase/limites_antispam.sql` (nuevo) | Límites, reintento idempotente e id ajeno | H-03, H-07 |
| `test/correo/checkout.test.mjs` | Test de `vuelta()` | H-08 |
| `test/temporadas/mis_temporadas_test.dart` | El doble comprueba que llega un id | H-07 |
| `tests/performance/` (nuevo) | Ver abajo | — |
| `docs/audit-360/` (nuevo) | Esta auditoría | — |

**No se han tocado:**
- Las dependencias: `pubspec.yaml`, `pubspec.lock` y las Edge Functions no cambian.
- Las tecnologías.
- Los tests existentes, salvo para comprobar más cosas.
- La configuración de seguridad.

Ninguna funcionalidad se ha eliminado.

## `tests/performance/`

| Archivo | Qué es |
|---|---|
| `README.md` | Cómo ejecutarlo todo |
| `semilla.sql` / `limpiar.sql` | Datos sintéticos reproducibles y su borrado exclusivo. Exigen `-v local=1` |
| `perfiles.json` | Perfiles de usuario (sustituyen a MiroFish) |
| `escenario.js` | k6 con los niveles `humo`, `carga`, `pico`, `aguante` y `estres`, umbrales y detección de accesos indebidos. Solo admite `127.0.0.1`/`localhost` |
| `concurrencia.js` / `concurrencia.sh` | El equipo entero pulsa «Voy» a la vez, y se comprueban las reglas al final |
| `correr.sh` | Lanza k6 con las claves locales sin escribirlas en ningún fichero |
| `equivalencia_rls.sql` | Huella de visibilidad por usuario, para cambios en RLS |
| `resultados/` | Resúmenes de k6 de esta auditoría |
