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
| [x] | 8. Liquidación entre compañeros (sustituida por la tesorería: hoy todo pasa por el equipo) | — |
| [x] | 8b. Cuotas marcadas a mano (sustituidas por los cobros de la tesorería) | — |
| | **Tesorería** (T1–T9, ver Decisiones → Dinero). Va antes que 9 y 10 | |
| [x] | T1. La carta deja de depender del saldo (neutra hasta 9/10); categorías de gasto arbitraje, equipaciones y otros | Tests de la carta; gasto con categoría nueva |
| [ ] | T2. Resend: Edge Function `avisos` (invitación con código, cuota nueva, pago por confirmar, recibo); la base de datos decide a quién y solo si quien lo pide lo hizo (`correos_aviso`). Código desplegado. **Falta**: el secreto `RESEND_API_KEY` y, para que lleguen a otras cuentas, un dominio verificado (`RESEND_FROM`); el SMTP de Supabase Auth por Resend también espera al dominio | Ana recibe la invitación y la acepta; clave mala o cuota ajena: ningún correo; con la clave quitada lo guardado no cambia |
| [x] | T3. Pagos con estado (tabla `pagos`): quien paga declara, quien recibe confirma o rechaza, se anula en vez de borrar. Los pagos entre compañeros y «Quién paga a quién» se retiraron en T9 | Pagar dos veces deja un pago; quien paga no confirma; anular conserva el historial |
| [x] | T4. Caja y cuotas: la cuota es deuda con la caja, importe por jugador y fecha límite (vencida calculada); se paga entera con un pago a la caja; migrar las cuotas actuales; correo de cuota nueva | Cuota de 15 €: pagar 10 € rechazado, 15 € aceptado; la caja sube solo al confirmar; cada jugador ve solo lo suyo |
| [ ] | T5. Stripe en modo prueba: `pagar-con-tarjeta` (la base de datos reserva el pago con el importe del cargo; solo claves `sk_test_`), `stripe-webhook` con firma HMAC y 5 min de margen que confirma una sola vez y cancela la sesión caducada, recibo por Resend. Solo cuotas (deudas con el equipo); el dinero va a la cuenta de prueba de Squadra. Código desplegado y comprobado sin claves (firma falsa → 400, sin clave → 503 sin reservar). **Falta**: secretos `STRIPE_SECRET_KEY` y `STRIPE_WEBHOOK_SECRET` y el endpoint del webhook en Stripe | Tarjeta 4242 apuntada una vez aunque el webhook se repita; firma falsa rechazada; caducada cancelada; claves solo en secretos |
| [x] | T6. Gastos pagados con la caja: solo el responsable, nunca por encima de lo que hay; se anulan, no se borran. Si solo afecta a algunos, se les pide con una cuota de importe por persona (`salidas_caja`, `lib/balance/caja.dart`) | La caja baja al registrarlo; más de lo que hay rechazado; anular devuelve el dinero; suma cero entre compañeros intacta |
| [x] | T7. Pantalla Tesorería (la antigua Balance): arriba una tarjeta con lo que te toca pagar o recibir y «Por confirmar»; debajo, pestañas Cobros, Gastos y saldos y Caja. En directo con Realtime (`revision_tesoreria`) y se vuelve a leer al volver a la app (tras pagar con Stripe). Sin filtro de movimientos ni justificantes | Tests de widget de cada flujo; Ana ve en directo la confirmación de Lucía contra Supabase real; `flutter build web` |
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
- La app sigue creciendo después de la entrega (24/11/2026): cuanto más completa, mejor.
- Clasificación (módulo 10): el usuario la quiere entera. El responsable la rellena a mano y, si el campeonato tiene una API pública, se importa de ahí; esa API se investiga al empezar el módulo, sin suponer que existe.
- Dinero (25/11/2026). Stripe y Resend son requisito del profesor; el ejemplo de referencia es su tienda mínima (`D:\proyectostripe`). Todo el dinero pasa por el equipo, como en esa tienda:
  - Los gastos compartidos y su balance se quedan tal cual pide el enunciado (apartado 4.5, suma cero).
  - Cobros: el responsable pide un importe fijo por persona y puede cambiarlo mientras no esté pagado. Se paga entero, una vez, con tarjeta (Stripe en modo prueba, nunca dinero real) o en mano (Bizum, efectivo, transferencia), y entonces lo confirma el responsable.
  - Saldos de los gastos: «Cobrar saldos» los pide como cobro «Saldo de gastos»; el equipo devuelve desde la caja a quien le deben y cuenta cuando este lo confirma. La caja sale como una fila más del balance para que la suma siga en cero.
  - Nadie se paga entre sí: «Quién paga a quién» era solo una ampliación opcional y se quitó. Se paga lo justo: nunca más de lo pendiente.
  - La carta de jugador no enseña dinero.
- Menú de secciones en el portátil: pasa del lateral a pestañas arriba, al estilo de FIFA. Maqueta: https://claude.ai/artifact/G6pjk8LVoNNXkNaEadUBzn. Elegida la variante B: logo y pestañas en una sola barra, la activa rellena con el color de su sección e inclinada, y un cuadrito de color en cada una.

## Diseño (24/11/2026: «carpeta del entrenador» con cromos)

Sustituye a «noche de partido». Fondo oscuro de pista (`lib/tema/tema_squadra.dart`), cada sección dentro de una carpeta con pinza y hoja cuadriculada (`lib/tema/carpeta.dart`) y una franja con su color: agenda azul, gastos verde, tesorería naranja, plantilla morado, documentos rosa. Títulos a mano (Kalam), cifras de marcador (Teko) y titulares en Anton. Mis temporadas es un menú de modos tipo juego de fútbol con bloques que llenan el alto y el próximo partido abajo. La plantilla se coloca en la pista por posiciones con banquillo; las cartas enseñan el puesto, nunca dinero; al aceptar una invitación se abre la carta del nuevo fichaje. Documentos son fundas de plástico con su pinza. Portátil (≥ 900 px): menú lateral de secciones; móvil: barra inferior. Las animaciones se anulan con «reducir movimiento».

## Verificación del módulo 4

Contra Supabase real (`test/supabase/recorrido_real_test.dart`): otra sesión recibe por Realtime el alta, el cambio de pabellón y la baja de una actividad y vuelve a leer la agenda. En los tests de widget (`test/agenda/recorrido_agenda_test.dart`): el jugador ve altas, cambios y bajas sin refrescar, la agenda se vuelve a leer al reconectar y un formulario abierto conserva el borrador y avisa si la temporada se archiva o el cargo baja mientras se edita.

## Verificación del módulo 5

`lib/gastos/reparto.dart` calcula sin interfaz el reparto igual (céntimos sobrantes por orden de selección, la misma regla que `privado.guardar_gasto`), valida el personalizado y formatea euros. `test/gastos/reparto_test.dart` cubre 10 € → 3,34 / 3,33 / 3,33, sumas exactas en cientos de combinaciones y el rechazo de 19,99 € sobre 20 €. `test/gastos/recorrido_gastos_test.dart`: el entrenador reparte 10 € entre tres jugadores sin duplicar el envío, el personalizado no se envía hasta cuadrar, al reabrir se conserva el orden, filtros por categoría y pagador, detalle y escritura oculta al jugador. Contra Supabase real: el reparto se guarda en orden, 19,99 € se rechaza al crear y al editar sin dejar registros parciales y el jugador no puede borrar ni tocar `repartos` directamente. La semilla carga los gastos del ejemplo del enunciado (120 € y 30 €) y la vista `saldos` da +80 / −25 / −55.

## Verificación del módulo 6 y de la tesorería

`lib/balance/balance.dart` calcula sin interfaz pagado, asignado y saldo por miembro y comprueba que la suma es cero; `conElEquipo` añade lo pagado al equipo por los cobros de saldo y las devoluciones confirmadas, con la caja como una fila más. `test/balance/balance_test.dart`: ejemplo del enunciado (150 €; +80, −25, −55), variante 4, sumas cero con muchos repartos y saldos arreglados a través del equipo. `test/balance/panel_balance_test.dart`: cobros con importes distintos, editar un importe, cobrar en mano, pagar con tarjeta o Bizum y confirmar, cobrar saldos y devolver, pagar con la caja sin pasar de lo que hay, temporada archivada y el balance del ejemplo con sus etiquetas. Contra Supabase real (`test/supabase/recorrido_real_test.dart`): sin pagos entre compañeros, cobrar saldos una vez por deuda, solo quien recibe confirma una devolución, nunca más de lo que hay en caja, reserva del pago con tarjeta sin confirmación a mano, Realtime de la tesorería y la vista `saldos` igual que el cálculo en Dart.

Las pruebas reales crean temporadas «Prueba automática …» y «Prueba de documentos …»; se borran con `supabase/demo/limpiar_pruebas.sql`.

## Verificación del módulo 7

`lib/documentos/`: el panel muestra cada documento en una funda (dos columnas en móvil, hasta cinco en portátil) y una ficha con «Abrir» para todos los miembros y «Editar»/«Eliminar» según el cargo y la autoría. La subida reserva la ficha (`preparar_documento`), envía el archivo a Storage contando los bytes para el progreso y la confirma (`confirmar_documento`); hasta entonces no aparece en la lista. Si falla, la funda queda con «Reintentar» (mismo id, sin duplicar) o «Descartar» (retira la reserva). Se abre con un enlace firmado de 60 s. Formato y tamaño se validan antes de subir con las mismas reglas que el bucket. `test/documentos/recorrido_documentos_test.dart`: progreso, fallo sin funda rota y reintento con el mismo id, descartar, rechazo de más de 10 MB, jugador que abre pero no sube ni borra, editor que no toca lo ajeno y borrado con confirmación. Contra Supabase real: una reserva sin archivo no se lista, subir dos veces con el mismo id deja un documento, el miembro descarga los mismos bytes, la cuenta ajena no ve la ficha ni descarga ni firma enlaces, y la retirada borra ficha y archivo. La temporada de demo tiene tres documentos de ejemplo.

Límites: en web el navegador envía el archivo de una vez y el progreso salta al final (en Android avanza por trozos). No se puede arrastrar un archivo a la funda; se elige con el selector. Las reservas que se queden a medias al cerrar la app no se ven, pero no se limpian solas.

## Verificación del módulo 7b

`miembros.puesto` guarda dónde juega cada uno (null = banquillo), aparte de su posición natural. `cambiar_alineacion` (poner, quitar, cambio con `p_por` o intercambio) y `completar_alineacion` bloquean la temporada, solo los aceptan responsable y editores, rechazan un puesto ocupado y al cuerpo técnico, y un índice único impide dos porteros, cierres o pívots. En la app: banquillo de 9 plazas bajo el campo, hoja de opciones por carta («Cambiar por…» con los de la misma posición primero, «Mandar al banquillo», «Sacar a la pista», ficha), huecos vacíos que se pulsan, arrastrar con ratón o con pulsación larga en móvil, «Completar alineación» y aviso «Juega de X» fuera de posición. `test/equipo/alineacion_test.dart` (cambio, hueco, completar, arrastre, entrenador, jugador sin permiso) y la prueba real contra Supabase.

## Cuentas de prueba

`supabase/demo/cuentas.sql` crea, con el correo ya confirmado: `lucia@squadra.test` (responsable), `ana@squadra.test` (capitana), `marcos@squadra.test` (jugador) y `nora@squadra.test` (ajena). `test/supabase` usa sus propias cuentas `prueba.*@squadra.test` para no llenar la demo. `supabase/demo/semilla.sql` crea la temporada compartida «Liga de invierno 2026-27» con actividades «Torneo de Navidad» (Ana responsable, Lucía capitana; Marcos no lo ve) y la archivada «Liga de verano 2026». `supabase/demo/relleno.sql` añade a la Liga de invierno un entrenador (Javi) y diez jugadores con posición y dorsal, en cuentas sin contraseña conocida, para que la plantilla salga completa: 5 en pista, 8 de 9 suplentes y un hueco libre. La contraseña está en `configuracion/cuentas_prueba.json`, fuera del repositorio.

## Verificación del módulo 1

`test/supabase/recorrido_real_test.dart` usa los servicios de la app contra el proyecto real (se activa con `SQUADRA_SUPABASE=1`). Pasa: crear temporada como responsable; código de Ana rechazado para Marcos y aún pendiente; aceptación simultánea de Ana con una sola membresía; Lucía recibe por Realtime el alta y el cambio de pabellón de Ana; actualización directa de Marcos rechazada sin cambiar la actividad; cambio de cargo aplicado en la siguiente escritura; recorte de fechas rechazado; temporada archivada legible y sin escritura; reactivación.

`test/agenda/cliente_en_directo_test.dart` fallaba de vez en cuando porque su servidor falso respondía después de cerrar el socket. Corregido en el propio test.

## Pendiente del usuario

- **Antes del módulo 12 (entrega y demo):** volver a activar «Confirm email» en Supabase → Authentication → Providers → Email. Está desactivada solo durante el desarrollo; sin ella, cualquiera podría registrarse con el correo de otro y aceptar su invitación.

- Añadir en Supabase → Authentication → URL Configuration las direcciones `squadra://auth/callback` y `http://localhost:5301/` (solo afecta al enlace de recuperación de contraseña): https://supabase.com/dashboard/project/yjajovrwnpobcwxffhsz/auth/url-configuration

- Para el pago con tarjeta y los correos: secretos `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET` y `RESEND_API_KEY` (plantilla en `supabase/functions/.env.example`) y el endpoint `…/functions/v1/stripe-webhook` en Stripe con `checkout.session.completed`, `checkout.session.async_payment_succeeded` y `checkout.session.expired`.
