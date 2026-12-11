# Hallazgos

Estados: **Corregido** (con prueba), **Pendiente** (en [PENDING.md](PENDING.md)), **Aceptado** (riesgo asumido y justificado), **Descartado** (falso positivo, con la razón).

| Id | Gravedad | Categoría | Dónde | Resumen | Estado |
|---|---|---|---|---|---|
| H-03 | ALTO | Abuso / coste | `privado.crear_invitacion`, `privado.crear_temporada` | Invitaciones ilimitadas = correos ilimitados desde Squadra | Corregido |
| H-21 | ALTO | Escalabilidad / abuso | 15 políticas RLS (`privado.mi_rol` por fila) | Una consulta sin filtro recorría con una función las filas de todos los equipos; crece con la BD | Corregido |
| H-05 | ALTO | Escalabilidad | `public.lista_convocados` y 3 más | La agenda era el 99,9 % del tiempo de BD bajo carga | Corregido (parcial, ver H-12) |
| H-07 | MEDIO | Integridad | `crear_temporada` + `formulario_temporada.dart` | Reintento tras perder la respuesta duplicaba la temporada | Corregido |
| H-08 | MEDIO | Seguridad | `functions/pagar-con-tarjeta/index.ts` | La vuelta de Stripe aceptaba cualquier web (redirección abierta) | Corregido |
| H-06 | MEDIO | Seguridad web | `web/_headers` (nuevo) | Sin `X-Frame-Options`/`frame-ancestors` ni HSTS | Corregido |
| H-11 | MEDIO | Escalabilidad / corrección | `lib/gastos/servicio_gastos.dart:120-394`, `servicio_documentos.dart:53` | Tesorería y documentos sin paginar; el tope de filas de PostgREST cortaría sin avisar | Corregido |
| H-12 | MEDIO | Rendimiento | `panel_agenda`, `panel_equipo`, `portada_temporada`, `mis_temporadas` | Cada «Voy» hace que todos los conectados recarguen la agenda entera; lecturas dobles al abrir | Corregido (la lectura doble al abrir se mantiene a propósito) |
| H-02 | MEDIO | Autenticación | Supabase Auth (hosted) | Protección de contraseñas filtradas desactivada | Descartado (requiere plan de pago) |
| H-04 | BAJO | Rendimiento BD | `votos_mvp`, `privado.cola_push` | Claves ajenas sin índice | Corregido |
| H-09 | BAJO | Funcional | `lib/cuenta/avisos_push.dart` | Token FCM renovado no se guardaba si los avisos se activaron en otra sesión | Corregido |
| H-10 | BAJO | Funcional | `lib/cuenta/pantalla_mi_cuenta.dart` | Si fallan las estadísticas se compartía un póster con ceros | Corregido |
| H-13 | BAJO | Sesión | 11 `showDialog` con navigator raíz | Un diálogo abierto sobrevive a la caducidad de la sesión | Corregido |
| H-14 | BAJO | Realtime | `portada_temporada.dart:95`, `panel_equipo.dart:62` | Sin resuscripción si el canal se cierra del todo | Corregido |
| H-01 | INFO | Supabase advisor | 5 funciones `*_push` | `SECURITY DEFINER` ejecutables por `authenticated` | Corregido (09/12) |
| H-22 | MEDIO | Abuso | Textos libres de temporadas, actividades, cuotas, gastos y documentos | Sin tope de longitud: 100.000 caracteres o 1 MB desde la API, que llegaban a correos, PDF y móviles | Corregido |
| H-23 | BAJO | Correo | `_compartido/servidor.ts` | Correos a cuentas de prueba `@squadra.test` rebotaban y restaban reputación al dominio | Corregido |
| H-17 | INFO | Supabase advisor | 3 índices `*_por_temporada` | «Índice sin usar» | Aceptado |
| H-20 | INFO | Supabase advisor | 4 envoltorios de H-05 | Saldrán como «search_path mutable» | Aceptado |
| H-15 | — | Flutter | `formulario_gasto.dart:69` | `!` sobre un participante que ya no es miembro | Descartado |
| H-16 | — | Supabase advisor | `actas`, `asistencias` | «Clave ajena sin índice» | Descartado |
| H-18 | — | Tests | `test/supabase/demo.sql` | Falla en la demo local | Descartado como regresión (preexistente) |
| H-19 | — | Lints extra | `close_sinks`, `only_throw_errors`, `unawaited_futures` | 13 avisos con reglas más estrictas | Descartado |

## Detalle

### H-03 · Invitaciones ilimitadas (ALTO) · Corregido
- **Causa:** cualquier cuenta puede crear temporadas (es su responsable) y `crear_invitacion` no tenía límite. La función `avisos` manda un correo por invitación con el remitente de Squadra.
- **Impacto:** spam con la reputación del dominio, cuota de Resend agotada (plan gratuito: 100 correos/día) y nadie recibe invitaciones ni recibos.
- **Solución:** como mucho 5 temporadas nuevas al día por cuenta y 40 invitaciones al día por temporada, con un cerrojo consultivo para que dos peticiones simultáneas no se salten el límite. Error `54000` con un mensaje claro.
- **Prueba:** `test/supabase/limites_antispam.sql`.
- **Riesgo residual (cerrado el 10/12):** 3 temporadas × 40 invitaciones = 120 > 100/día de Resend. `20261210160000_limite_correos.sql` limita los correos que pide la app a 30 al día por cuenta y 60 en total, por debajo del tope de Resend.

### H-21 · RLS que evalúa una función por fila (ALTO) · Corregido
- **Evidencia (prueba de volumen):** `select count(*) from actividades` como jugador, que es lo mismo que `GET /rest/v1/actividades?select=id` sin filtro, tarda **29 ms con 1.000 usuarios y 254 ms con 10.000**. Crece en línea con el total de filas de todos los equipos. Cualquier cuenta puede pedirla en bucle: es barata para el cliente y cara para el servidor.
- **Causa:** las políticas eran `privado.mi_rol(temporada_id) is not null`. Como el argumento es una columna, la función `SECURITY DEFINER` se ejecuta en cada fila, también en las que luego se descartan.
- **Solución:** `privado.mis_temporadas(roles)` devuelve una vez las temporadas del usuario (con el rol pedido, si se indica) y cada política queda como `temporada_id in (select privado.mis_temporadas(...))`. Las condiciones son las mismas en las 15 políticas.
- **Prueba de equivalencia:** `tests/performance/equivalencia_rls.sql` guarda, para 80 usuarios, cuántas filas ve cada uno y una huella de su contenido en las 15 tablas:
  - los usuarios: todos los de la demo, que cubren los 4 cargos, y 40 sintéticos;
  - se añadieron 3 fichas en sus tres estados para cubrir la política más compleja;
  - antes y después la salida es **idéntica**.
- **Medido con 10.000 usuarios:**
  - consulta sin filtro: 254 → 4,9 ms;
  - agenda: 39,7 → 32,2 ms;
  - recorrer las 15 tablas con los 80 usuarios: 145 → 4,3 s.

### H-05 · Coste de la agenda (ALTO) · Corregido en parte
- **Evidencia:** `pg_stat_statements` durante el estrés. La consulta de la agenda sumó 1.062 s de 1.063 s de tiempo de BD, con 92 ms de media.
- **Causa:** por cada actividad se calculan 4 columnas. Cada una pasa por un envoltorio con `SET search_path` y una función `SECURITY DEFINER`, también con `SET`. Eso son 8 cambios de configuración por fila y además Postgres no puede integrar los envoltorios en la consulta.
- **Solución:** quitar el `SET` solo de los 4 envoltorios públicos. Son `SECURITY INVOKER` y solo llaman a una función con el esquema escrito, así que el `search_path` no cambia lo que ejecutan. Las funciones de `privado` lo conservan.
- **Medido:** 55 → 35 ms por agenda de 60 actividades sin carga. Con 1.000 usuarios simultáneos, el p95 de lectura pasa de 4,61 s a 0,67 s (ver [PERFORMANCE.md](PERFORMANCE.md)).

### H-07 · `crear_temporada` no idempotente (MEDIO) · Corregido
- **Escenario:** el servidor crea la temporada pero la respuesta se pierde. El formulario sigue abierto, el usuario pulsa otra vez y se crea una segunda temporada.
- **Solución:** la app genera el `p_id` una vez por formulario. Un reintento con el mismo id devuelve la misma temporada, y otra cuenta que use ese id recibe `23505`. Sin `p_id` funciona como antes, así que las apps ya instaladas siguen valiendo.
- **Prueba:** `limites_antispam.sql` (reintento y id ajeno) y `mis_temporadas_test.dart` (se manda un id).

### H-08 · Redirección abierta en Stripe (MEDIO) · Corregido
- **Causa:** `vuelta()` aceptaba cualquier `http(s)://`, y Stripe redirige ahí al terminar el pago.
- **Solución:** solo se acepta el origen de `squadra.lmpablos.com` o `localhost`/`127.0.0.1` por http (desarrollo). Cualquier otra dirección vuelve a la página del servidor.
- **Prueba:** `test/correo/checkout.test.mjs`, que cubre dominios parecidos, `javascript:`, http sin cifrar y valores no válidos.

### H-06 · Cabeceras de seguridad (MEDIO) · Corregido (en producción desde 2026-12-03)
- **Evidencia:** `curl -I https://squadra.lmpablos.com/` solo devuelve `nosniff` y `referrer-policy`.
- **Solución:** `web/_headers` con `X-Frame-Options: DENY`, `frame-ancestors 'none'` y HSTS. La CSP completa llegó el 10/12 (`web/_headers` y `web/arranque.js`), probada en local y en producción sin violaciones.

### H-11 · Tesorería sin paginar (MEDIO) · Corregido
- `gastos`, `pagos`, `cuotas`, `salidas` y `documentos` se piden sin `.range()`. El balance se calcula en el cliente.
- Si una temporada supera el tope de filas de PostgREST (1.000 por defecto en Supabase), los saldos saldrían mal sin ningún error.
- Con el uso previsto (≈25 miembros, una temporada) no se llega, pero no hay ninguna protección.
- **Corrección (2026-12-04):** `leerTodo` (`lib/comun/paginas.dart`) pide páginas de 500 con `.range()` hasta recibir una incompleta. Lo usan `gastos`, `pagos`, `cuotas`, `salidas_caja` y `documentos`. Las salidas añaden `id` al orden, para que el corte entre páginas sea estable. Probado con `test/comun/paginas_test.dart` y con el recorrido real en la pila local.

### H-12 · Recargas completas por Realtime (MEDIO) · Corregido lo principal
- Cada cambio de `revision_agenda` (cualquier «Voy») hacía que todos los clientes conectados a esa temporada volvieran a bajar la agenda entera.
- **Corrección** (`20261204110000_agenda_por_actividad.sql` y commit 678148b):
  - cada cambio guarda en `temporadas.ultima_actividad` qué actividad cambió;
  - la agenda, la portada y el equipo releen solo esa (una fila en vez de toda la temporada), o la quitan si se borró;
  - si falta un aviso entre medias (salto en `revision_agenda`), si cambió el acta (también cambian las estadísticas) o es el primer aviso tras conectar, releen todo como antes;
  - quien pulsa «Voy» también relee solo esa actividad;
  - las apps ya instaladas ignoran la columna y siguen recargando todo.
- Probado con tests de widgets, con el cliente Realtime simulado (saltos y duplicados) y de extremo a extremo con Realtime real en la pila local (`recorrido_real_test`).
- **Resto (2026-12-04):** el menú pide solo las actividades de hoy en adelante (`listar(..., desdeDia:)`, que se traduce en `fecha >= hoy` en el servidor; probado en `recorrido_real_test`).
- **Lectura doble al abrir: se mantiene a propósito.** La primera lectura sale antes de que el canal esté suscrito, y el aviso `conectada` relee para no perder un cambio que llegue entre medias. Quitarla cambiaría corrección por una lectura.

### H-13 · Diálogos sobre el navegador raíz (BAJO) · Corregido
- Los diálogos y selectores de fecha de la zona de cuenta se abrían en el navegador raíz. Si la sesión caducaba, el diálogo seguía encima del acceso.
- **Corrección (2026-12-04):** `useRootNavigator: false` en los 10 que faltaban (agenda, calendario, cuotas y Mi perfil). Test: `puerta_cuenta_test` «un diálogo abierto se cierra si la sesión termina».

### H-14 · Sin resuscripción en la portada y el equipo (BAJO) · Corregido
- **Corrección (2026-12-04):** `PortadaTemporada` y `PanelEquipo` usan el mismo `Timer` de 10 s que `PanelAgenda`. Si el canal se cierra o da error, se suscriben de nuevo, y el aviso `conectada` relee. Tests en `mis_temporadas_test` y `alineacion_test`.

### H-02 · Contraseñas filtradas (MEDIO) · Descartado
Aviso del Security Advisor. Se activa en *Authentication → Policies*. Según la documentación de Supabase, requiere plan Pro.

### H-22 y H-23 · Corregidos el 09/12
- **H-22:** `20261209110000_topes_y_push_privado.sql` añade `CHECK (char_length(...) <= N)` y los formularios usan `LengthLimitingTextInputFormatter` con el mismo tope. Prueba: `test/supabase/topes_de_texto.sql`.
- **H-23:** `enviarCorreo` descarta `.test`, `.example`, `.invalid` y `.localhost` antes de llamar a Resend. Prueba en `test/correo/envio.test.mjs`.
- **H-01:** la misma migración pasa las cinco funciones a `privado` con un envoltorio invocador; el asesor ya no las señala.

### H-17, H-20 · Aceptados
- **H-17:** los índices están sin usar porque producción tiene pocos datos; las consultas por temporada los necesitarán.
- **H-20:** justificado en H-05. El 11/12 se intentó fijar el `search_path` para callar el aviso y se retiró antes de publicarlo, porque devolvía la lentitud de la agenda.

### Descartados
- **H-15:** `repartos` tiene una clave ajena a `miembros` sin cascada y ninguna función borra miembros, así que no puede existir un participante que ya no sea miembro.
- **H-16:** las claves primarias de `actas (actividad_id)` y `asistencias (actividad_id, usuario_id)` ya empiezan por `actividad_id`, que es único, y el borrado en cascada las usa.
- **H-18:** la demo local tiene 7 actividades y 8 convocados tras las pruebas manuales de días anteriores. El test solo vale para una demo recién cargada y falla igual antes y después de los cambios.
- **H-19:**
  - `close_sinks`: los `StreamController` de los servicios se liberan quitando el canal en `onCancel`.
  - `only_throw_errors`: avisos en dobles de test.
  - `unawaited_futures` en `panel_documentos.dart:118`: la subida sigue en segundo plano a propósito y gestiona sus propios errores.
