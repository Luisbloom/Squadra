# Plan · Squadra

Variante 4, «Temporada de Club», del enunciado de `docs/requisitos.md`, que manda sobre este plan. Replanificado el 23 de noviembre de 2026 tras revisar el trabajo anterior.

## Punto de partida (23/11/2026)

- Hechos por Codex y con tests: arranque, cuenta, temporadas, invitaciones y equipo, agenda (con suscripción Realtime ya escrita).
- Se verificaron contra un PostgreSQL local, **no contra el proyecto Supabase real**. Auth, Realtime y Storage reales están sin probar.
- El SQL se conserva: lectura por RLS, toda escritura por funciones `security definer` (`public.*` llama a `privado.*`), reparto con redondeo en `privado.guardar_gasto`, vista `saldos`, bucket privado `documentos-temporada` de 10 MB y Realtime sobre `temporadas.revision_agenda`. El esquema remoto coincide con `supabase/migrations/` y las cuatro migraciones constan en el historial.
- Se quitó la portada de club de muestra (jugadores, jornada y clasificación inventados).
- El diseño actual es genérico y se rehace en los módulos 2 y 3.

## Módulos

| Hecho | Módulo | Comprobación |
| --- | --- | --- |
| [x] | 1. Auditoría y limpieza: quitar la portada, cerrar avisos de seguridad, historial de migraciones, recorrido real contra Supabase | Crear temporada, invitar, correo equivocado y correcto, cambiar cargo, archivar y reactivar, actividad, en Chrome y Android contra Supabase |
| [x] | 2. Dirección de diseño: maquetas de las pantallas clave en móvil y escritorio | Aprobación del usuario |
| [x] | 3. Tema y pantallas existentes con el nuevo diseño | Capturas a 390 y 1440 px, teclado abierto, texto al 200 %, tests al día |
| [x] | 4. Agenda en directo | Dos sesiones reales: alta, cambio de pabellón y baja sin recargar; reconexión; guardar tras archivar o bajar de cargo |
| [x] | 5. Gastos y repartos (`lib/gastos/`) | 10 € → 3,34 / 3,33 / 3,33 y se conserva al reabrir; 20 € con 19,99 € rechazado sin registros parciales; filtros; doble envío |
| [x] | 6. Balance (`lib/balance/`) | Ejemplo de 150 €: +80, −25, −55; suma cero; «Debe recibir», «Debe aportar», «Al día» |
| [x] | 7. Documentos privados (`lib/documentos/`) | PDF/JPEG/PNG ≤ 10 MB con progreso, reintento sin fichas rotas, descarga legítima y rechazo a cuenta ajena |
| [x] | 7b. Alineación y cambios en la plantilla: puesto en pista guardado (distinto de la posición natural), cambios titular↔suplente tocando o arrastrando cartas, huecos vacíos, «Completar alineación», aviso de fuera de posición, banquillo bajo el campo. Solo responsable y editores (`supabase/migrations/…_alineacion.sql`, `lib/equipo/`) | Cambio con banquillo y vuelta; puesto ocupado rechazado; el entrenador no entra en pista; jugador lector no puede; dos cambios a la vez sin pasar de 5 |
| [x] | 8. Liquidación: «Marcar como pagado» en quién paga a quién, transferencias guardadas y saldo pendiente recalculado (`lib/balance/`) | Ejemplo de 150 €: Marcos paga 25 € a Ana y su saldo queda a 0; suma cero; solo pagador o receptor la registran; deshacer |
| [x] | 8b. Cuotas: el responsable pide una cantidad a los miembros que elija (p. ej. «Cuota de diciembre», 15 €) y marca quién le ha pagado; cada jugador ve solo sus cuotas, pendientes o pagadas (`lib/balance/cuotas.dart`) | Solo el responsable crea y marca; el jugador ve solo lo suyo; marcar dos veces no cambia nada; no se borra una cuota con pagos |
| [ ] | **Tesorería** (sustituye a la parte manual de 8 y 8b y al antiguo 11; ver Decisiones → Tesorería). Va antes que 9 y 10 | |
| [x] | T1. La carta deja de depender del saldo (neutra hasta 9/10); categorías de gasto arbitraje, equipaciones y otros | Tests de la carta; gasto con categoría nueva |
| [ ] | T2. Resend: Edge Function `avisos` (invitación con código, cuota nueva, pago por confirmar, recibo); la base de datos decide a quién y solo si quien lo pide lo hizo (`correos_aviso`). Código desplegado. **Falta**: el secreto `RESEND_API_KEY` y, para que lleguen a otras cuentas, un dominio verificado (`RESEND_FROM`); el SMTP de Supabase Auth por Resend también espera al dominio | Ana recibe la invitación y la acepta; clave mala o cuota ajena: ningún correo; con la clave quitada lo guardado no cambia |
| [x] | T3. Pagos con estado (amplía `transferencias`): quien paga declara, quien recibe confirma o rechaza, quien recibe puede apuntarlo directo, anular en vez de borrar; vuelve «Quién paga a quién» (algoritmo de `9d23d42`); correo al receptor. Cada pago es el importe exacto pendiente | Quien paga no puede confirmar; confirmar dos veces deja un pago; importe distinto de lo pendiente rechazado, también con dos envíos a la vez; anular conserva el historial |
| [x] | T4. Caja y cuotas: la cuota es deuda con la caja, importe por jugador y fecha límite (vencida calculada); se paga entera con un pago a la caja; migrar las cuotas actuales; correo de cuota nueva | Cuota de 15 €: pagar 10 € rechazado, 15 € aceptado; la caja sube solo al confirmar; cada jugador ve solo lo suyo |
| [ ] | T5. Stripe en modo prueba: `pagar-con-tarjeta` (la base de datos reserva el pago con el importe del cargo; solo claves `sk_test_`), `stripe-webhook` con firma HMAC y 5 min de margen que confirma una sola vez y cancela la sesión caducada, recibo por Resend. Solo cuotas (deudas con el equipo); el dinero va a la cuenta de prueba de Squadra. Código desplegado y comprobado sin claves (firma falsa → 400, sin clave → 503 sin reservar). **Falta**: secretos `STRIPE_SECRET_KEY` y `STRIPE_WEBHOOK_SECRET` y el endpoint del webhook en Stripe | Tarjeta 4242 apuntada una vez aunque el webhook se repita; firma falsa rechazada; caducada cancelada; claves solo en secretos |
| [x] | T6. Gastos pagados con la caja: solo el responsable, nunca por encima de lo que hay; se anulan, no se borran. Si solo afecta a algunos, se les pide con una cuota de importe por persona (`salidas_caja`, `lib/balance/caja.dart`) | La caja baja al registrarlo; más de lo que hay rechazado; anular devuelve el dinero; suma cero entre compañeros intacta |
| [x] | T7. Pantalla Tesorería (la antigua Balance), en una sola hoja de arriba abajo: «Por confirmar», caja, cuotas, «Quién paga a quién», saldos entre compañeros y movimientos. En directo con Realtime (`revision_tesoreria`) y se vuelve a leer al volver a la app (tras pagar con Stripe). Gastos sigue en su propia sección. Sin pestañas internas, sin filtro de movimientos y sin justificantes: se dejan para después | Tests de widget de cada flujo; Ana ve en directo la confirmación de Lucía contra Supabase real; `flutter build web` |
| [ ] | T8. Recordatorio de cuota vencida: pg_cron a las 8:00 UTC llama a `recordatorios` con un secreto de Vault; una vez por cargo (`recordado_el`). Desplegado; sin secreto → 401. **Falta**: `RESEND_API_KEY` | Una cuota vencida manda un solo correo |
| [x] | T9. Todo al equipo (25/11/2026, a petición del usuario y siguiendo el ejemplo del profesor, `D:\proyectostripe`): fuera los pagos entre compañeros y «Quién paga a quién»; los cobros tienen importe fijo por persona que el responsable cambia mientras no esté pagado; «Cobrar saldos» convierte lo que cada uno debe por los gastos en un cobro; el equipo devuelve desde la caja a quien le deben y cuenta cuando este lo confirma; la caja sale como una fila más del balance (suma cero). Webhook también con `async_payment_succeeded` y Checkout con el correo del jugador; `supabase/functions/.env.example` | Widget: cobrar saldos, pagar, devolver y confirmar, editar importe; real: `registrar_pago` rechazado, cobrar saldos una vez por deuda, devolución acotada y solo la confirma quien la recibe, vista = Dart |
| [ ] | 9. Asistencia y convocatoria: «Voy / No voy» en entrenamientos y partidos, recuento para el capitán y convocatoria de cada partido con un tope de 14 (5 en pista + 9 suplentes, regla 3 de la FIFA; el reglamento de la liga puede bajarlo) (`lib/agenda/`) | Dos sesiones: el jugador confirma y el capitán lo ve en directo; no se cambia tras archivar |
| [ ] | 10. Clasificación y estadísticas: equipos de la liga y resultados de cada jornada (los mete el responsable; importación desde la API del campeonato si existe una), tabla calculada y goleadores de tu equipo en sus cartas | Tabla con 3/1/0 puntos, GF, GC y diferencia correctos; desempates; solo el responsable la edita; todos la ven |
| [ ] | 12. Entrega: semilla de demo (con documentos), pruebas contra Supabase, README y guion de demo | Seguir el README desde cero |
| [ ] | 13. Demo final con dos sesiones y revisión de diseño y código | Guion completo |

Ideas para después, sin orden: exportar gastos a CSV, agenda sin conexión, recordatorios antes de los partidos, encuestas para elegir fecha.

## Criterios de aceptación → módulo

| Criterio | Módulo |
| --- | --- |
| Crear temporada y quedar como responsable | 1 |
| Código emitido para otro correo rechazado y sigue disponible | 1 |
| Aceptación doble simultánea → una membresía | 1, 8 |
| Un editor añade actividad y otra sesión la ve | 4 |
| Lector actualiza una actividad directamente contra Supabase → rechazado | 8 |
| 10 € entre tres → 3,34 / 3,33 / 3,33 | 5 |
| 20 € con reparto de 19,99 € → rechazado sin registros parciales | 5, 8 |
| Ejemplo de 150 € con saldos +80 / −25 / −55 | 6 |
| Cuenta ajena descarga un archivo → rechazado | 7, 8 |
| Archivar con un formulario abierto → mensaje y agenda intacta | 4 |
| Variante 4: la capitana cambia el pabellón y el jugador lo ve; 10 € entre tres jugadores se conserva al reabrir | 4, 5 |

## Decisiones

- Responsable = propietario. Entrenador y capitán = editores. Jugador = lector.
- La agenda escucha `UPDATE` en su fila de `temporadas` (un disparador sube `revision_agenda` en cada alta, cambio o baja) y vuelve a consultar las actividades. Así Realtime respeta la RLS de `temporadas` sin publicar la tabla de actividades.
- Escrituras solo por funciones de base de datos: validan rol, autoría, archivo y datos en la misma transacción.
- Commits pequeños en español, uno o varios por módulo verificado.
- La protección de contraseñas filtradas de Supabase Auth requiere el plan Pro; se deja desactivada.
- La app sigue creciendo después de la entrega (24/11/2026): cuanto más completa, mejor. La liquidación (módulo 8) es además la ampliación opcional «Liquidación de saldos» del enunciado.
- Clasificación (módulo 10): el usuario la quiere entera. El responsable la rellena a mano y, si el campeonato tiene una API pública, se importa de ahí; esa API se investiga al empezar el módulo, sin suponer que existe.
- Tesorería (25/11/2026): Stripe y Resend son requisito del profesor. Dos cuentas que no se mezclan: entre compañeros (gastos y balance del enunciado, suma cero) y con la caja del equipo (cuotas y gastos pagados con la caja). Pagos con Stripe en modo prueba, nunca dinero real, solo para deudas con el equipo; Connect queda fuera. Entre compañeros se paga por Bizum, efectivo o transferencia y lo confirma quien recibe. Se paga lo justo: cada pago es exactamente lo pendiente, sin pagos parciales, sin pagar de más ni por adelantado. Sin reembolsos de la caja: quien compra algo para el equipo lo apunta como gasto entre compañeros. La carta deja de depender del dinero.
- Todo al equipo (25/11/2026): el usuario pidió que todo el dinero vaya al equipo con importes fijos que el responsable pueda cambiar, como la tienda de ejemplo del profesor. Los gastos compartidos y su balance se quedan (obligatorios, apartado 4.5); «Quién paga a quién» era solo una ampliación opcional y se quita. Los saldos se pagan al equipo (cobro «Saldo de gastos») y el equipo devuelve.
- Pagos (24/11/2026, sustituido por Tesorería): todos los pagos se harán dentro de la app y se apuntarán solos, nada «en mano». Por eso se quitó «Quién paga a quién» con «He pagado / He cobrado» y las funciones `registrar_transferencia` / `deshacer_transferencia`: un jugador podía dejar su deuda a cero sin pagar. La tabla `transferencias` y su resta en los saldos se quedan: ahí escribirá el servidor (webhook de Stripe) al confirmarse un cobro. Las cuotas se marcan a mano solo hasta que exista el pago en la app (módulo 11, aún en pausa).
- Menú de secciones en el portátil: pasa del lateral a pestañas arriba, al estilo de FIFA. Maqueta: https://claude.ai/artifact/G6pjk8LVoNNXkNaEadUBzn. Elegida la variante B: logo y pestañas en una sola barra, la activa rellena con el color de su sección e inclinada, y un cuadrito de color en cada una.

## Diseño (24/11/2026: «carpeta del entrenador» con cromos)

Sustituye a «noche de partido». Fondo oscuro de pista (`lib/tema/tema_squadra.dart`), cada sección dentro de una carpeta con pinza y hoja cuadriculada (`lib/tema/carpeta.dart`) y una franja con su color: agenda azul, gastos verde, balance naranja, plantilla morado, documentos rosa. Títulos a mano (Kalam), cifras de marcador (Teko) y titulares en Anton. Mis temporadas es un menú de modos tipo juego de fútbol con bloques que llenan el alto y el próximo partido abajo. La plantilla se coloca en la pista por posiciones con banquillo; el balance son cartas de cada miembro (oro, plata o bronce según el saldo) y una hoja de quién paga a quién; al aceptar una invitación se abre la carta del nuevo fichaje. Documentos son fundas de plástico con su pinza. Portátil (≥ 900 px): menú lateral de secciones; móvil: barra inferior. Las animaciones se anulan con «reducir movimiento».

## Verificación del módulo 4

Contra Supabase real (`test/supabase/recorrido_real_test.dart`): otra sesión recibe por Realtime el alta, el cambio de pabellón y la baja de una actividad y vuelve a leer la agenda. En los tests de widget (`test/agenda/recorrido_agenda_test.dart`): el jugador ve altas, cambios y bajas sin refrescar, la agenda se vuelve a leer al reconectar y un formulario abierto conserva el borrador y avisa si la temporada se archiva o el cargo baja mientras se edita.

## Verificación del módulo 5

`lib/gastos/reparto.dart` calcula sin interfaz el reparto igual (céntimos sobrantes por orden de selección, la misma regla que `privado.guardar_gasto`), valida el personalizado y formatea euros. `test/gastos/reparto_test.dart` cubre 10 € → 3,34 / 3,33 / 3,33, sumas exactas en cientos de combinaciones y el rechazo de 19,99 € sobre 20 €. `test/gastos/recorrido_gastos_test.dart`: el entrenador reparte 10 € entre tres jugadores sin duplicar el envío, el personalizado no se envía hasta cuadrar, al reabrir se conserva el orden, filtros por categoría y pagador, detalle y escritura oculta al jugador. Contra Supabase real: el reparto se guarda en orden, 19,99 € se rechaza al crear y al editar sin dejar registros parciales y el jugador no puede borrar ni tocar `repartos` directamente. La semilla carga los gastos del ejemplo del enunciado (120 € y 30 €) y la vista `saldos` da +80 / −25 / −55.

## Verificación del módulo 6

`lib/balance/balance.dart` calcula sin interfaz pagado, asignado y saldo por miembro y comprueba que la suma es cero. `test/balance/balance_test.dart`: ejemplo del enunciado (150 €; +80, −25, −55), variante 4 (el entrenador paga 10 € para tres jugadores), sin gastos y sumas cero con muchos repartos. `test/balance/panel_balance_test.dart`: la pantalla muestra «Debes aportar 25,00 €», los saldos con signo y las etiquetas «Debe recibir», «Debe aportar» y «Al día». Contra Supabase real, el cálculo en Dart coincide con la vista `saldos`.

## Verificación del módulo 7

`lib/documentos/`: el panel muestra cada documento en una funda (dos columnas en móvil, hasta cinco en portátil) y una ficha con «Abrir» para todos los miembros y «Editar»/«Eliminar» según el cargo y la autoría. La subida reserva la ficha (`preparar_documento`), envía el archivo a Storage contando los bytes para el progreso y la confirma (`confirmar_documento`); hasta entonces no aparece en la lista. Si falla, la funda queda con «Reintentar» (mismo id, sin duplicar) o «Descartar» (retira la reserva). Se abre con un enlace firmado de 60 s. Formato y tamaño se validan antes de subir con las mismas reglas que el bucket. `test/documentos/recorrido_documentos_test.dart`: progreso, fallo sin funda rota y reintento con el mismo id, descartar, rechazo de más de 10 MB, jugador que abre pero no sube ni borra, editor que no toca lo ajeno y borrado con confirmación. Contra Supabase real: una reserva sin archivo no se lista, subir dos veces con el mismo id deja un documento, el miembro descarga los mismos bytes, la cuenta ajena no ve la ficha ni descarga ni firma enlaces, y la retirada borra ficha y archivo. La temporada de demo tiene tres documentos de ejemplo.

Límites: en web el navegador envía el archivo de una vez y el progreso salta al final (en Android avanza por trozos). No se puede arrastrar un archivo a la funda; se elige con el selector. Las reservas que se queden a medias al cerrar la app no se ven, pero no se limpian solas.

## Verificación del módulo 7b

`miembros.puesto` guarda dónde juega cada uno (null = banquillo), aparte de su posición natural. `cambiar_alineacion` (poner, quitar, cambio con `p_por` o intercambio) y `completar_alineacion` bloquean la temporada, solo los aceptan responsable y editores, rechazan un puesto ocupado y al cuerpo técnico, y un índice único impide dos porteros, cierres o pívots. En la app: banquillo de 9 plazas bajo el campo, hoja de opciones por carta («Cambiar por…» con los de la misma posición primero, «Mandar al banquillo», «Sacar a la pista», ficha), huecos vacíos que se pulsan, arrastrar con ratón o con pulsación larga en móvil, «Completar alineación» y aviso «Juega de X» fuera de posición. `test/equipo/alineacion_test.dart` (cambio, hueco, completar, arrastre, entrenador, jugador sin permiso) y la prueba real contra Supabase.

## Verificación del módulo 8

`public.transferencias` guarda los pagos hechos entre miembros; `registrar_transferencia` y `deshacer_transferencia` solo las acepta quien paga o quien cobra (también un jugador lector), nunca con la temporada archivada, y repetir el mismo id no duplica. La vista `saldos` resta lo transferido (`saldo_centimos` es el pendiente; añade `enviado_centimos` y `recibido_centimos`). En la app, `calcularBalance` recibe las transferencias, así que el saldo pendiente sale igual en el balance, las cartas, la portada, la moneda de la barra y Mis temporadas. En «Quién paga a quién» cada parte ve «He pagado X a Y» o «He cobrado X de Y», y debajo «Pagos hechos» con «Deshacer». `test/balance/balance_test.dart`: Marcos paga 25 € a Ana y queda a 0, Ana a +55, suma cero, y deshacer vuelve al saldo original. `test/balance/panel_balance_test.dart`: marcar y deshacer, quien no es parte no ve los botones y en una temporada archivada están desactivados. Contra Supabase real: la editora ajena y el insert directo se rechazan, el doble envío deja un pago, la vista coincide con el cálculo en Dart, archivada no se deshace y quien cobró sí puede.

Actualización (24/11/2026): la parte de marcar pagos a mano se retiró (ver Decisiones → Pagos). Queda la tabla, la vista y el cálculo del saldo pendiente.

Límite: la moneda de saldo de la barra superior no se refresca al marcar un pago hasta volver a abrir la temporada (igual que al guardar un gasto).

## Verificación del módulo 8b

Pedido por el usuario el 24/11/2026: «que cada uno pague lo que el encargado marque, no más», y «de la manera más sencilla, como lo hacen otras apps». Copia el modelo de Spond y TeamSnap: el administrador crea un cobro con concepto e importe para varios miembros y marca a mano quién ha pagado (en mano o por Bizum). El encargado es el responsable. `cuotas` y `cargos_cuota`: cada cargo se paga entero y una sola vez (`pagado_el`). La RLS deja a cada miembro ver solo su cargo; el responsable los ve todos. `crear_cuota` (mismo importe para todos, sin duplicar con el mismo id), `marcar_cuota` y `eliminar_cuota` (rechazada si hay pagos marcados) solo los acepta el responsable con la temporada activa. En Balance, arriba del todo: el responsable ve «Nueva cuota», cada cuota con «Cobrado X de Y · n de m han pagado» y una casilla por persona; el jugador ve «Tus cuotas» con «Pendiente» o «Pagado el …». Las cuotas no cambian los saldos de gastos. Tests de widget (crear, marcar, el jugador solo ve lo suyo) y prueba real (editora rechazada, jugador sin marcar ni escribir directo, marcar dos veces conserva la fecha, no se borra con pagos).

Límite: el mismo importe para todos en cada cuota; para cantidades distintas se crean dos cuotas.

## Cuentas de prueba

`supabase/demo/cuentas.sql` crea, con el correo ya confirmado: `lucia@squadra.test` (responsable), `ana@squadra.test` (capitana), `marcos@squadra.test` (jugador) y `nora@squadra.test` (ajena). `test/supabase` usa sus propias cuentas `prueba.*@squadra.test` para no llenar la demo. `supabase/demo/semilla.sql` crea la temporada compartida «Liga de invierno 2026-27» con actividades «Torneo de Navidad» (Ana responsable, Lucía capitana; Marcos no lo ve) y la archivada «Liga de verano 2026». `supabase/demo/relleno.sql` añade a la Liga de invierno un entrenador (Javi) y diez jugadores con posición y dorsal, en cuentas sin contraseña conocida, para que la plantilla salga completa: 5 en pista, 8 de 9 suplentes y un hueco libre. La contraseña está en `configuracion/cuentas_prueba.json`, fuera del repositorio.

## Verificación del módulo 1

`test/supabase/recorrido_real_test.dart` usa los servicios de la app contra el proyecto real (se activa con `SQUADRA_SUPABASE=1`). Pasa: crear temporada como responsable; código de Ana rechazado para Marcos y aún pendiente; aceptación simultánea de Ana con una sola membresía; Lucía recibe por Realtime el alta y el cambio de pabellón de Ana; actualización directa de Marcos rechazada sin cambiar la actividad; cambio de cargo aplicado en la siguiente escritura; recorte de fechas rechazado; temporada archivada legible y sin escritura; reactivación.

`test/agenda/cliente_en_directo_test.dart` fallaba de vez en cuando porque su servidor falso respondía después de cerrar el socket. Corregido en el propio test.

## Pendiente del usuario

- **Antes del módulo 12 (entrega y demo):** volver a activar «Confirm email» en Supabase → Authentication → Providers → Email. Está desactivada solo durante el desarrollo; sin ella, cualquiera podría registrarse con el correo de otro y aceptar su invitación.

- Añadir en Supabase → Authentication → URL Configuration las direcciones `squadra://auth/callback` y `http://localhost:5301/` (solo afecta al enlace de recuperación de contraseña): https://supabase.com/dashboard/project/yjajovrwnpobcwxffhsz/auth/url-configuration
