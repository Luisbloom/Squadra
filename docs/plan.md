# Plan · Squadra

## Cierre de la revisión del 30/11

- Demo reproducible y pruebas de integración sobre datos aislados.
- Rectificación de gastos con historial y reembolso confirmado por el beneficiario.
- Estado del envío de avisos y de la sincronización en tesorería.
- Nombres de temporadas legibles y un único cargo deportivo por tarjeta.
- APK de Android con identidad propia, firma de publicación y verificación de builds.

Lo que la app tiene que hacer está en `docs/requisitos.md`, que manda sobre este plan. Replanificado el 23 de noviembre de 2026 tras revisar el trabajo anterior.

El [plan de continuación del 26 de noviembre](superpowers/plans/2026-11-26-continuacion-squadra.md) recoge el orden de trabajo y las verificaciones de aquella etapa.

## Agenda y gastos compartidos · 28/11

- [x] Agenda. En Chrome, con dos cuentas de la Liga de invierno, la capitana cambió la ubicación y el jugador vio el nuevo pabellón, la dirección y «Cómo llegar» con la agenda abierta. La prueba de widget comprobó que la URL de Google Maps usa el destino actualizado.
- [x] Gastos. En Supabase, una cuenta con cargo de entrenador registró 10 € y una cuenta de jugador releyó los importes 334, 333 y 333 céntimos en el orden elegido. Repetir la solicitud conservó un único gasto. Pasaron los dos recorridos reales, las 106 pruebas locales y la prueba SQL de cuotas. Compilaciones web y APK de depuración verificadas.

## Alineación por partido · 27/11

En Inicio, si el próximo partido aún no tiene convocados, se muestra el último encuentro jugado con convocatoria. Si tampoco existe, una tarjeta compacta con el escudo, el nombre del equipo y el número de integrantes abre la plantilla.

- Guardar los puestos de cada encuentro en su convocatoria. Verificar que cambiar un titular o un suplente conserva la alineación de los demás encuentros.
- En Plantilla, mostrar la lista de integrantes en «Equipo completo» y editar titulares y banquillo desde «Próximo partido». Comprobar los permisos y la convocatoria vacía.
- En Inicio, mostrar los convocados y sus puestos para el próximo encuentro. Cuando ya se hayan jugado todos, recuperar el más reciente. Comprobar también una temporada sin partidos.

Implementado el 27/11. El análisis de Flutter terminó limpio y pasaron 104 pruebas locales. Se aplicó la migración en Supabase y pasaron los dos recorridos reales al repetir una espera agotada de Realtime. El recorrido de temporada guardó a Marcos como pívot en la ida y como ala en la vuelta, y comprobó ambos puestos desde su cuenta de jugador. La prueba SQL verificó también el cambio de titular, la liberación de plaza al marcar «No voy» y los permisos de escritura.

## Acceso con Google · 27/11

Añadir Google al acceso y al alta desde el formulario de cuenta. El servicio de cuenta iniciará OAuth con Supabase y reutilizará el retorno web o Android y la observación de sesión. Comprobar el botón sin rellenar el formulario, ejecutar las pruebas Flutter y compilar la web. La prueba con una cuenta real requiere habilitar Google en Supabase con el cliente OAuth web de Squadra.

## Cuotas por Stripe, sin adelantos · 27/11

El responsable fija el importe de cada jugador. El jugador autoriza esa cifra en Stripe Checkout. El webhook firmado confirma el pago, actualiza la tesorería y deja preparado el recibo para su envío. La cuota queda reservada mientras se resuelve el pago. Si cambia el importe antes de empezar a pagar, el jugador debe revisar la nueva cifra.

Esta decisión sustituye los adelantos y el registro o confirmación manual de movimientos que aparecen en el historial de módulos. La caja conserva los movimientos anteriores para consulta. La integración gestiona cobros de jugadores.

Verificación local del 27/11: análisis de Flutter limpio, 98 pruebas superadas y compilación web correcta. Pasaron las cinco pruebas de Node con proveedores simulados y los tres scripts SQL en PostgreSQL 17.12. Se comprobó que un jugador solo puede iniciar su cargo exacto y que carece de permisos para confirmar el pago o modificar el libro de cobros.

El 27/11 se aplicaron las dos migraciones de cuotas exactas y cobros exclusivos por Stripe en Supabase alojado y se publicaron las cuatro funciones. Pasaron los dos recorridos contra el proyecto, incluido el rechazo de adelantos, y las pruebas SQL de cuotas y recibos. El primer intento del recorrido en directo agotó la espera de Realtime. La repetición pasó.

Stripe Checkout confirmó una inscripción de prueba de 20 €. La caja registró un único ingreso de 20 €, con 0 € pendientes y un recibo generado. La temporada de verificación quedó archivada. La cuenta de integración usa una dirección `.test`. El 03/12 Resend registró como entregado («delivered») un recibo de 10 € en el buzón de otra persona, ajeno a la cuenta de Resend.

Stripe reenvió el evento de prueba `evt_1UgNnlGy90Rd3oNI1Bc1Hoho` al webhook de Squadra y registró cero entregas pendientes. Antes y después del reenvío, el pago de integración `0f8e11cc-3942-4a63-83e5-b0a76eb2ed0a` seguía confirmado con un abono de 2.000 céntimos y un recibo pendiente de aceptación. En los secretos de Supabase figura `RESEND_API_KEY` y falta `RESEND_FROM`, por lo que la función usa `onboarding@resend.dev`. Desde el 30/11 `RESEND_FROM` usa `recibos@avisos.lmpablos.com`, del dominio verificado.

## Mejora de Mi perfil · 26/11

- [x] Foto privada en la carta de jugador, con vista previa incluso sin temporada. Se puede encuadrar, sustituir y quitar desde Mi perfil. Solo se guarda el retrato JPEG de 384 × 384 píxeles (hasta 96 KiB). Encuadre y guardado verificados en Chrome, y permisos de lectura y escritura comprobados con cuentas de prueba.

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
| | **Tesorería** (T1–T9, ver Decisiones → Dinero). Va antes del módulo 9 | |
| [x] | T1. La carta deja de depender del saldo; categorías de gasto arbitraje, equipaciones y otros | Tests de la carta; gasto con categoría nueva |
| [x] | T2. Avisos por Resend desplegados. El recibo se guarda junto al pago y se reintenta si falla el envío. | El aviso de inscripción y el recibo de 20 € llegaron al buzón controlado; Gmail clasificó el recibo como spam. Llegada a un segundo destinatario verificada el 03/12. |
| [x] | T3. Pagos con estado (tabla `pagos`): quien paga declara, quien recibe confirma o rechaza, se anula en vez de borrar. Los pagos entre compañeros y «Quién paga a quién» se retiraron en T9 | Pagar dos veces deja un pago; quien paga no confirma; anular conserva el historial |
| [x] | T4. Caja y cuotas: la cuota es deuda con la caja, importe por jugador y fecha límite (vencida calculada); se paga entera con un pago a la caja; migrar las cuotas actuales; correo de cuota nueva | Cuota de 15 €: pagar 10 € rechazado, 15 € aceptado; la caja sube solo al confirmar; cada jugador ve solo lo suyo |
| [x] | T5. Stripe de prueba en funcionamiento. Supabase confirma un único abono con sesión de Checkout de 20 € por «Inscripción de la liga». | Reenvío verificado con un único abono y recibo. Al expirar otra sesión en Stripe, Supabase canceló la reserva y abrió un nuevo Checkout para la misma cuota. La caja conservó 0 € ingresados y 20 € pendientes. |
| [x] | T6. Gastos pagados con la caja: solo el responsable, nunca por encima de lo que hay; se anulan, no se borran. Si solo afecta a algunos, se les pide con una cuota de importe por persona (`salidas_caja`, `lib/balance/caja.dart`) | La caja baja al registrarlo; más de lo que hay rechazado; anular devuelve el dinero; suma cero entre compañeros intacta |
| [x] | T7. Pantalla Tesorería (la antigua Balance): arriba una tarjeta con lo que te toca pagar o recibir y «Por confirmar»; debajo, pestañas Cobros, Gastos y saldos y Caja. En directo con Realtime (`revision_tesoreria`) y se vuelve a leer al volver a la app (tras pagar con Stripe). Sin filtro de movimientos ni justificantes | Tests de widget de cada flujo; Ana ve en directo la confirmación de Lucía contra Supabase real; `flutter build web` |
| [x] | T8. Recordatorios con reserva por cargo y confirmación posterior a la aceptación por Resend. Ventanas de reintento cada 15 min entre las 08:00 y las 22:45 UTC. | El cron entregó el recordatorio de una cuota de prueba en la bandeja de entrada. Dos ejecuciones simultáneas reservaron ese cargo una sola vez. También se verificaron el reintento, el lote parcial y la exclusión de una cuota pagada. |
| [x] | T9. Todo al equipo (25/11/2026, a petición del usuario): fuera los pagos entre compañeros y «Quién paga a quién»; los cobros tienen importe fijo por persona que el responsable cambia mientras no esté pagado; «Cobrar saldos» convierte lo que cada uno debe por los gastos en un cobro; el equipo devuelve desde la caja a quien le deben y cuenta cuando este lo confirma; la caja sale como una fila más del balance (suma cero). Webhook también con `async_payment_succeeded` y Checkout con el correo del jugador; `supabase/functions/.env.example` | Widget: cobrar saldos, pagar, devolver y confirmar, editar importe; real: `registrar_pago` rechazado, cobrar saldos una vez por deuda, devolución acotada y solo la confirma quien la recibe, vista = Dart |
| [x] | 9. Asistencia en entrenamientos y partidos, recuento en directo y convocatoria por partido hasta 14 miembros | Dos sesiones reales, cambio de respuesta, temporada archivada y dos editores compitiendo por la plaza 14 verificados |
| [x] | 12. Demo y README: semilla de demo (con documentos), pruebas contra Supabase y README | 30/11: README seguido desde un clon limpio de `main` (todo en verde); `scripts/demo-local.ps1 -Probar` en frío: SQL de `test/supabase` y los dos recorridos reales pasan |
| [x] | 13. Demo final con dos sesiones y revisión de diseño y código | 30/11: `demo-local.ps1 -Chrome` en frío: capitana y jugador en dos sesiones de Chrome (agenda en directo) y foto de perfil pasan |

Primera función extra (01/12): **exportar gastos a CSV**. En Gastos, «Exportar CSV» guarda una fila por participante y el resumen de saldos: el saldo de los gastos, lo pendiente tras los cobros de saldo y devoluciones de la caja (mismo cálculo que Tesorería) y el estado «Pagado», «Devuelto», «Al día» o «Pendiente» (`lib/gastos/exportar_csv.dart`, `test/gastos/exportar_csv_test.dart`: ejemplo de 150 €, pagos y devoluciones parciales, escape de fórmulas). Verificado en Android el 01/12.

Ampliación (03/12): **convocatoria con lista de espera y promoción automática**. Marcar «Voy» en un partido convoca si quedan plazas (14) y, si no, pone al jugador al final de la lista de espera. Una baja, o quitar a un convocado sin sustituto, da la plaza al primero de la lista. Responsables y editores pueden reordenar la lista (para que el primero sea quien elijan) y convocar directamente a quien marcó «Voy»; con la convocatoria llena eligen a quién sustituye, y el sustituido no vuelve solo a la lista. Los entrenadores no entran en la lista. Los partidos ya jugados conservan su convocatoria. Todas las operaciones bloquean la temporada, así que dos peticiones a la vez por la última plaza dejan a una convocada y a la otra en espera (`supabase/migrations/20261203090000_lista_de_espera.sql`, `test/supabase/recordatorios_y_convocatoria.sql`, `test/agenda/recorrido_agenda_test.dart`).

En la web, la temporada y la sección abiertas se guardan en la URL (`/temporada/<id>/<seccion>` desde el 11/12; antes `#/temporada/…`, `lib/comun/ubicacion.dart`) y se restauran al recargar. Comprobado por el usuario en Chrome el 01/12.

Ideas para después, sin orden: agenda sin conexión, recordatorios antes de los partidos, encuestas para elegir fecha.

## Ampliación propia · 03/12 (aprobada)

Historia de la demo: me apunto → entro desde la lista de espera → me llega el aviso → juego → me votan MVP → mi carta sube.

| Hecho | Módulo | Depende de | Comprobación |
| --- | --- | --- | --- |
| [x] | A1. Acta del partido (SQL). Tablas `actas` (resultado, fin de la votación = acta + 24 h) y `estadisticas_partido` (goles y asistencias por convocado). `guardar_acta`: solo responsable y editores, solo partidos ya empezados, solo convocados, sin negativos; se puede corregir hasta que cierre la votación | — | SQL: lector rechazado, no convocado rechazado, partido futuro rechazado, corrección conserva una fila por jugador |
| [x] | A2. Voto MVP (SQL). `votos_mvp` con clave (partido, votante): un voto por cabeza. `votar_mvp`: solo convocados, no a uno mismo, solo a convocados, solo dentro de las 24 h; se puede cambiar el voto mientras siga abierta. El recuento (`mvp_partido`) solo se ve al cerrar; empate = MVP compartido | A1 | SQL: autovoto, no convocado y fuera de plazo rechazados; dos votos simultáneos del mismo jugador dejan uno (dos sesiones reales); recuento y empate |
| [x] | A3. Pantallas de acta y voto (`lib/partido/`). En la tarjeta de un partido jugado: «Acta» para el cuerpo técnico (resultado, goles y asistencias de cada convocado) y «Votar MVP» con cuenta atrás para los convocados; al cerrar, el MVP y el resultado | A1, A2 | Widget: rellenar y corregir acta, votar y cambiar voto, plazo vencido, error con «Reintentar» (hecho); capturas a 390 y 1440 px en `documentacion/capturas/ampliacion/` |
| [x] | A4. Cartas que evolucionan. `estadisticas_temporada` (partidos, goles, asistencias, MVP) en la carta de Plantilla y Mi perfil; distintivo dorado para el MVP del último partido cerrado | A2 | Widget de la carta con y sin estadísticas y con distintivo; texto al 200 %; capturas |
| [x] | C1. Agenda en el calendario (.ics). Enlace privado por miembro (token aleatorio, regenerable, se anula al salir de la temporada). Edge Function `calendario` sin JWT que, con el token, devuelve la agenda de la temporada en iCalendar. En Mi perfil: «Suscribirme al calendario» (webcal://) y «Cambiar enlace» | — | SQL (`test/supabase/calendario.sql`): enlace estable, renovado, ajeno y anulado al salir. Deno (`supabase/functions/calendario/ics_test.ts`): zona de Madrid, partido que cruza la medianoche, escapes y líneas de 75 octetos. Función servida en local: 200 con `text/calendar` y 404 con un token inventado. Desplegada: el 09/12 el proyecto alojado responde 404 a un token inventado. **Pendiente del usuario**: suscribirse desde Google Calendar con el enlace de Mi perfil |
| [x] | P1. Avisos push en la web. Claves VAPID en los secretos de Supabase, tabla de suscripciones por dispositivo, service worker en `web/`, activación voluntaria en Mi perfil. Avisos: «Has entrado en la convocatoria» (también por promoción), «Eres el 1.º en espera» y el recordatorio de la víspera del partido con pg_cron | lista de espera | SQL (`test/supabase/avisos_push.sql`): validación de la suscripción, nadie recibe aviso por lo que hace él mismo, promoción y 1.º en espera sin repetir, víspera una vez, 2xx/500/410 y desactivar. Deno (`supabase/functions/push/web_push_test.ts`): el aviso cifrado se descifra como en el navegador y la firma VAPID se verifica. En local: la función rechaza llamadas sin secreto (401), el cron la llama por pg_net y FCM real responde 404/410 a un endpoint inventado, que se borra. Al cerrar sesión se desactivan los avisos del navegador. Real (03/12): activado en Zen (Firefox, servicio de Mozilla) desde squadra.lmpablos.com y llegó el aviso de prueba |

| [x] | P2. Avisos push en la APK con Firebase Cloud Messaging. **Necesita del usuario**: proyecto de Firebase, `google-services.json` y la cuenta de servicio como secreto de Supabase. Mismos avisos que P1, enviados por la misma función según el tipo de dispositivo | P1 | SQL: token `fcm:` validado y con la misma cola. Deno (`push/fcm_test.ts`): JWT RS256 de la cuenta de servicio verificado y traducción de respuestas de FCM. Real: Google da el token de acceso con la cuenta de servicio y FCM responde «token no válido» (410) a uno inventado. APK debug compila con `google-services.json`. Aplicado en el Supabase alojado (migración, secreto `FIREBASE_SERVICE_ACCOUNT`, función `push`). Real (03/12): aviso recibido en un Android con la app cerrada (barra de notificaciones) y abierta (mensaje dentro de la app) |

La carta pasa de plata a oro cuando el jugador ha sido MVP alguna vez, muestra partidos (PJ), goles (G) y asistencias (A) y lleva el distintivo «MVP» si lo fue del último partido cerrado. Se ve en Inicio, Plantilla y Mi perfil; si las estadísticas no se pueden leer, la carta sale igual en plata.

Añadido el 03/12 a petición del usuario:

- [x] **S1. Compartir tu carta como imagen.** En Mi perfil, «Compartir mi carta» abre un póster 4:5 (1080 × 1350) con la carta, el equipo, la temporada y PJ/G/A/MVP; en oro si fue MVP. Se comparte con el menú del sistema (en la web, el del navegador o una descarga). De paso, la carta de Mi perfil recibe ya sus estadísticas y su foto. Test: el botón genera un PNG de 1080 × 1350; probado en un Android real hasta el menú de compartir.

Orden: A1 → A2 → A3 → A4 → C1 → P1 → P2. Cada módulo es un commit. Aplicado en el Supabase alojado con permiso del usuario el 03/12.

## Comprobaciones de los requisitos → módulo

| Comprobación | Módulo |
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
| La capitana cambia el pabellón y el jugador lo ve; 10 € entre tres jugadores se conserva al reabrir | 4, 5 |

## Decisiones

- Responsable = propietario. Entrenador y capitán = editores. Jugador = lector.
- La agenda escucha `UPDATE` en su fila de `temporadas` (un disparador sube `revision_agenda` en cada alta, cambio o baja) y vuelve a consultar las actividades. Así Realtime respeta la RLS de `temporadas` sin publicar la tabla de actividades. Desde la auditoría 360 (H-12), `ultima_actividad` dice qué actividad cambió y, si no falta ningún aviso, se relee solo esa.
- Escrituras solo por funciones de base de datos: validan rol, autoría, archivo y datos en la misma transacción.
- Commits pequeños en español, uno o varios por módulo verificado.
- La protección de contraseñas filtradas de Supabase Auth requiere el plan Pro; se deja desactivada.
- La app sigue creciendo (24/11/2026): cuanto más completa, mejor.
- El 26/11/2026 se retiró la clasificación de liga del alcance. Queda como idea futura.
- Historial de dinero (25/11/2026), sustituido por la decisión del 27/11. Los cobros van con Stripe y los correos con Resend.
  - Los gastos compartidos y su balance se quedan como piden los requisitos (suma cero).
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

`lib/gastos/reparto.dart` calcula sin interfaz el reparto igual (céntimos sobrantes por orden de selección, la misma regla que `privado.guardar_gasto`), valida el personalizado y formatea euros. `test/gastos/reparto_test.dart` cubre 10 € → 3,34 / 3,33 / 3,33, sumas exactas en cientos de combinaciones y el rechazo de 19,99 € sobre 20 €. `test/gastos/recorrido_gastos_test.dart`: el entrenador reparte 10 € entre tres jugadores sin duplicar el envío, el personalizado no se envía hasta cuadrar, al reabrir se conserva el orden, filtros por categoría y pagador, detalle y escritura oculta al jugador. Contra Supabase real: el reparto se guarda en orden, 19,99 € se rechaza al crear y al editar sin dejar registros parciales y el jugador no puede borrar ni tocar `repartos` directamente. La semilla carga los gastos de ejemplo (120 € y 30 €) y la vista `saldos` da +80 / −25 / −55.

## Verificación del módulo 6 y de la tesorería

`lib/balance/balance.dart` calcula sin interfaz pagado, asignado y saldo por miembro y comprueba que la suma es cero; `conElEquipo` añade lo pagado al equipo por los cobros de saldo y las devoluciones confirmadas, con la caja como una fila más. `test/balance/balance_test.dart`: ejemplo de 150 € (+80, −25, −55), el reparto de 10 € entre tres, sumas cero con muchos repartos y saldos arreglados a través del equipo. `test/balance/panel_balance_test.dart`: cobros con importes distintos, editar un importe, cobrar en mano, pagar con tarjeta o Bizum y confirmar, cobrar saldos y devolver, pagar con la caja sin pasar de lo que hay, temporada archivada y el balance del ejemplo con sus etiquetas. Contra Supabase real (`test/supabase/recorrido_real_test.dart`): sin pagos entre compañeros, cobrar saldos una vez por deuda, solo quien recibe confirma una devolución, nunca más de lo que hay en caja, reserva del pago con tarjeta sin confirmación a mano, Realtime de la tesorería y la vista `saldos` igual que el cálculo en Dart.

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

- **Hecho (2026-12-09): SMTP propio para los correos de Supabase Auth con Resend.** Clave «Supabase Auth» (solo envío, dominio `avisos.lmpablos.com`), remitente `no-responder@avisos.lmpablos.com` por `smtp.resend.com:465` y las plantillas de `supabase/templates/` con sus asuntos. Prueba: un alta con `delivered@resend.dev` en el proyecto alojado dejó «Confirma tu cuenta de Squadra» como entregado en Resend; la cuenta de prueba se borró después. Comparte con los correos de la app el límite gratuito de Resend: 100 al día.

- La confirmación por correo quedó activada el 27/11 en Supabase alojado. Auth informa de que el registro está abierto y la confirmación automática está desactivada. Desde el 09/12 los correos de Auth salen por el SMTP de Resend con las plantillas de `supabase/templates/`.

- El proyecto alojado envió dos correos de recuperación al buzón controlado. El enlace web contenía `http://localhost:5301/` y el de Android contenía `squadra://auth/callback`. Es lo esperado: la app pide volver a la dirección desde la que se abrió, y aquella prueba se hizo en local. El 01/12 se comprobó que el proyecto alojado ya tiene como Site URL `https://squadra.lmpablos.com/` y esa dirección en las redirecciones permitidas.

- Por decisión del usuario, la app usa las claves de prueba actuales de Stripe y Resend.

- **Hecho (10/12):** el usuario suscribió la agenda desde Google Calendar con «Suscribirme al calendario» y aparecen los partidos.

- **Publicado el 10/12:** refuerzo del panel, verificación por correo (el usuario confirmó que llega el código) y Mi perfil ordenado (PR #36 a #39). El usuario lo probó todo en producción el mismo día, incluidos el selector de temporada de la carta y la ventana de verificación.

## Recibos en PDF · 09/12 (a petición del usuario)

- [x] R1. Cada pago confirmado a la caja tiene su recibo en PDF, adjunto al correo «Pago confirmado» y descargable desde Tesorería («Recibo»). `datos_recibo` (migración `20261209100000_recibo_pdf.sql`) solo da los datos a quien pagó y al servidor; `_compartido/recibo_pdf.ts` escribe el PDF sin dependencias; función `recibo` para la descarga. No es una factura. Pruebas: Deno (`recibo_pdf_test.ts`: xref, longitud, tildes y «€» en WinAnsi, paréntesis), Node (el correo del recibo lleva el PDF y el reintento lo repite igual), SQL (`test/supabase/recibo_pdf.sql`: sin recibo antes de confirmar, un compañero no lo ve, el servidor sí, anónimo sin permiso) y widget (solo quien pagó ve «Recibo»). pdf.js lee el texto completo y lo dibuja.

## Revisión general · 09/12

`flutter analyze` sin avisos, 138 pruebas de Flutter y 6 de Node en verde. `scripts/demo-local.ps1 -Probar` regeneró la demo desde cero: `test/supabase/demo.sql`, los otros nueve SQL y los dos recorridos reales pasan. Las 7 Edge Functions están activas en el proyecto alojado. Documentación puesta al día con las ampliaciones del 01 al 04/12.

## Pruebas de intrusión · 09/12

Contra la demo local, con una cuenta ajena (Nora) y un jugador (Marcos), se intentaron las 29 escrituras sobre la Liga de invierno: cambiar cargos, ceder el cargo de responsable, editar o borrar actividades, actas, gastos, cuotas, devoluciones, documentos, escudo y recibos ajenos. Las 64 llamadas se rechazaron y la huella de todas las tablas quedó idéntica. Tampoco pasaron las escrituras directas en tablas (`PATCH`, `POST` y `DELETE` sobre `miembros`, `pagos`, `gastos` y `perfiles`), las lecturas de invitaciones, calendarios, votos y cargos ajenos, ni los ataques a Storage: documentos de otra temporada, la foto de otra persona, HTML disfrazado de JPEG y archivos de más de 96 KB. Además, se rechazan las trampas de lógica de quien sí es miembro: votarse como MVP, pagar una cuota por un importe distinto, aceptar una invitación de otro correo, importes negativos o descuadrados, cobrar a alguien de fuera o devolver más de lo debido.

Hallazgo corregido: los textos libres no tenían tope, de modo que un responsable podía guardar desde la API un nombre de 100.000 caracteres o un concepto de 1 MB. Ese texto acaba en los correos, en el PDF y en todos los móviles del equipo. Ahora `20261209110000_topes_y_push_privado.sql` los limita en la base de datos (120 caracteres los títulos, 200 las direcciones y 1000 las notas) y los formularios cortan en el mismo punto. Prueba: `test/supabase/topes_de_texto.sql`. En la misma migración, las cinco funciones de avisos push pasan a `privado` con un envoltorio invocador, lo que quita cinco avisos del asesor de seguridad.

En producción solo se hicieron sondeos que no cambian nada: las funciones sin sesión responden 401, un JWT con `alg=none` o un `service_role` falso se rechazan, el webhook sin firma válida responde 400 y la web mantiene sus cuatro cabeceras de seguridad.

Desplegado el 09/12: las migraciones `20261209100000_recibo_pdf.sql` y `20261209110000_topes_y_push_privado.sql` y las funciones `recibo`, `stripe-webhook` y `recordatorios`. El asesor de seguridad baja de 10 avisos a 5: los cuatro `search_path` aceptados en H-20 y la protección de contraseñas filtradas, que exige el plan Pro. La web con el botón «Recibo» y los topes en los formularios está publicada en Cloudflare Pages.

## Repaso final · 09/12

- **Repositorio:** `main` contiene todo, no hay secretos en Git y no quedan TODO.
- **Supabase:** las 49 migraciones del repositorio coinciden con las aplicadas y las 8 Edge Functions están activas. Las tareas de recordatorios, vísperas y push se ejecutan sin fallos en 7 días. `recordatorios` dio 3 respuestas 503 de la plataforma en 62 llamadas; la siguiente pasada de 15 minutos lo recupera. El asesor de rendimiento solo muestra lo ya aceptado en H-16 y H-17.
- **Resend:** el dominio envía. Dos correos antiguos rebotaron porque iban a cuentas de prueba `@squadra.test`. Ahora `enviarCorreo` descarta los dominios reservados (`.test`, `.example`, `.invalid`, `.localhost`) para no restar reputación al dominio, con su prueba en `test/correo/envio.test.mjs`. Hay que desplegar `avisos`, `recordatorios` y `stripe-webhook` para que lo lleven.
- **Web:** HTTPS con HSTS y cabeceras de seguridad. Las cinco páginas legales sirven su propio contenido y `main.dart.js` coincide con la compilación de `main`.

## Administrador y conservación de recibos · 10/12 (a petición del usuario)

- **Administrador.** `20261210090000_super_admin.sql`: tabla `privado.superadmins` (alta solo por SQL) y funciones `admin_*` con envoltorio invocador en `public`, que rechazan a cualquier otra cuenta. Panel en `lib/admin/`: cifras, gráficas de 12 meses (altas, cobros, actividades), miembros por cargo, cobros por método, todas las temporadas (archivar, reactivar, traspasar responsable) y todos los usuarios. Se eligió un panel aparte en lugar de convertir al admin en responsable de todas las temporadas, para no tocar la RLS ni las ~40 funciones de permisos. Pruebas: `test/supabase/super_admin.sql` y `test/admin/panel_admin_test.dart`.
- **Conservación de recibos.** `20261210100000_conservar_recibos.sql`: un trigger impide borrar (también en cascada o con `TRUNCATE`) un pago confirmado o anulado durante 6 años (art. 30 del Código de Comercio; la LGT pide 4). Antes, eliminar la cuenta borraba los pagos de las temporadas en las que la persona estaba sola; ahora esas temporadas se archivan y anonimizan (art. 17.3.b RGPD). Textos de privacidad y de borrado de cuenta actualizados. Prueba: `test/supabase/conservar_recibos.sql`.
- **Panel de administración completo** (a petición del usuario, con una imagen de referencia). `20261210110000_panel_admin.sql`: registro de acciones (`privado.registro_admin`), bloqueo de cuentas, pagos de toda la plataforma, estado del sistema (pg_cron, colas, Storage) y cifras con comparación mensual. Pantalla completa con menú lateral (Resumen, Temporadas, Usuarios, Pagos, Registro y Sistema), gráficas con `fl_chart` (paleta validada para daltonismo sobre fondo oscuro) y tablas paginadas con búsqueda, filtros y orden. Revisado con capturas renderizadas con las fuentes reales.
- **Control total del administrador** (a petición del usuario). `20261210120000_admin_total.sql` y Edge Function `admin`: eliminar cuentas (mismo proceso que «Eliminar mi cuenta») y temporadas sin recibos con sus documentos, editar temporadas, cambiar cargos, quitar miembros sin movimientos, listar y borrar actividades, renombrar, cerrar sesiones y dar o quitar el rol. Límites: ni la propia cuenta ni otro administrador, ni un responsable con equipo; los recibos siguen protegidos por el trigger. Confirmación escribiendo ELIMINAR. Pruebas: `test/supabase/admin_total.sql`, `test/admin/panel_admin_test.dart` y prueba de extremo a extremo de la función contra la demo local.
- **Revisión de seguridad del administrador** (a petición del usuario; el rol pasa a llamarse «Administrador»). `20261210130000_administrador.sql`: dos fallos corregidos. (1) Una cuenta de administrador bloqueada o con las sesiones cerradas seguía operando con su token hasta que caducaba (hasta 1 h): ahora `soy_superadmin` exige que la sesión del token exista y que la cuenta no esté bloqueada ni eliminada. (2) Un administrador podía bloquear a otro por la API (el panel lo ocultaba): ahora hay que quitarle antes el rol. Revisado sin hallazgos: comprobación de permisos en cada función, funciones de borrado solo para el servidor, protección de recibos, validación de textos y fechas, y CSV a salvo de fórmulas.
- **Verificación en dos pasos del administrador** (a petición del usuario). TOTP de Supabase Auth: QR para Google Authenticator, Duo Mobile o similar (`qr_flutter`) y código de 6 cifras antes del panel (`lib/admin/verificacion_admin.dart`); `exigir_superadmin` rechaza los tokens sin `aal2`. Probado contra el Auth local: solo con contraseña se niega, un código inventado no vale, el de la app sí, y sin el código no se puede quitar la verificación.
- **Ataques de inyección SQL** (a petición del usuario). Revisión del código (sin SQL dinámico) y de la exposición de la base de datos (RLS en todas las tablas, sin escritura directa, sin GraphQL, sin funciones para anónimos) más `scripts/ataques_inyeccion.mjs`: 58 ataques contra la demo local, todos frenados y la base de datos intacta.
- **Invitaciones con código corto y QR** (a petición del usuario). `20261210150000_invitaciones_cortas.sql`: el código pasa de UUID a 8 caracteres sin ambigüedades (`K7QM-2XPA`), normalizado en el servidor (`privado.hash_codigo_invitacion`: acepta minúsculas, espacios y el separador «-»; los UUID antiguos siguen valiendo). Al crear la invitación se muestra un QR con `https://squadra.lmpablos.com/unirse/<código>` (con almohadilla, `/#/unirse/…`, hasta el 11/12; esos enlaces se siguen entendiendo) y botones para copiar el código o el enlace; ese enlace abre «Unirse con código» con el código escrito. El correo enseña el código con su separador «-» y su botón «Unirme al equipo» usa el mismo enlace. Pruebas: `test/supabase/invitaciones_cortas.sql`, `test/equipo/*`, `test/comun/ubicacion_test.dart` y `plantilla_correo_test.ts`.
- **Escaneo 360 de seguridad** (a petición del usuario). Muchos ángulos (auth y MFA, pagos, recibos, Stripe, Storage, PDF, calendario, correo, cabeceras, secretos, Android, dependencias, RGPD) con ataques contra la demo local. Tres fallos corregidos: inyección en el `.ics` con caracteres sin escapar, cupo de correo agotable por una sola cuenta (`20261210160000_limite_correos.sql`: 30 al día por cuenta y 60 en total) y contraseña mínima de 8. Hecho en paneles: DMARC `p=quarantine`, mínimo de 8 en Supabase Auth y token de 15 minutos.
- **Verificación en dos pasos para toda la app** (sigue el escaneo). El servidor exige el código a las cuentas con app de verificación para cualquier petición, no solo el panel (`20261210170000_verificacion_obligatoria.sql`), y la app lo pide al entrar. Desplegado el 10/12; quitada la URL de red local de *Redirect URLs*.
- **Verificación en dos pasos para cualquier usuario** (a petición del usuario): interruptor en «Mi perfil» para activarla con QR o quitarla con confirmación.

## Refuerzo del acceso al panel · 10/12

- Comprobar en las funciones SQL la antigüedad de la última verificación TOTP de la sesión. El límite es de 15 minutos para consultar el panel y 5 minutos para bloquear cuentas, cambiar administradores, cerrar sesiones o borrar usuarios y temporadas. Cubrir ambos límites con pruebas SQL.
- Adaptar el panel Flutter a la caducidad que aplica el servidor. Pedir el código al vencer el plazo y retomar la operación cuando el servidor haya rechazado la petición antes de ejecutarla. Verificar el flujo con pruebas de widget.
- Registrar la entrada al panel y proteger el historial de acciones. Comprobar los permisos y la procedencia de los datos registrados.
- Implementado en la rama `seguridad-acceso-admin` y verificado en la demo local: 20 pruebas SQL, 150 de widget, 15 de Deno, análisis limpio, 58/58 ataques de inyección frenados y 16 comprobaciones de extremo a extremo con Auth real (caducidad a los 5 y 15 minutos aunque se renueve el token, borrado por la Edge, asientos con sesión, IP y navegador, y registro imposible de reescribir o borrar).
- **Verificación por correo** (a petición del usuario): elegir app, correo o ambas en «Mi perfil»; al entrar con ambas se elige; «¿Has perdido el móvil?» entra por correo y quita la app, con el panel cerrado 24 horas para administradores (`20261210190000_verificacion_por_correo.sql`, Edge `segundo-paso`). Verificado en local: 21 pruebas SQL, 152 de widget, 15 de Deno, 21 comprobaciones de extremo a extremo, 58/58 ataques. Sin recorrido en navegador (extensión de Chrome desconectada).
- **Mi perfil más ordenado** (a petición del usuario): botón «Verificación en dos pasos» con su propia pantalla (app, correo y qué hacer si se pierde el móvil); «Avisos en este dispositivo» pasa a «Notificaciones»; la carta tiene un selector de temporada, también archivadas, para verla y compartirla en cualquiera.
- En el plan gratuito documentado para Squadra, Supabase aplica un límite por IP de 15 peticiones por minuto con ráfagas de hasta 30 para crear o verificar retos MFA. El proveedor reserva el hook por intento a los planes Teams y Enterprise. [Límites de Auth](https://supabase.com/docs/guides/auth/rate-limits) · [Disponibilidad de hooks](https://supabase.com/docs/guides/auth/auth-hooks)

## Landing pública y web profesional · 10-11/12

- **Landing pública** (a petición del usuario, estilo web de comunidad y sin capturas de la app).
  - La carta de jugador es idéntica a la de la app y el visitante la personaliza.
  - Fotos propias generadas con IA a partir de `docs/encargo-fotos-ia.md`.
  - Pie con «Desarrollada por Luis Miguel Pablos Orge».
  - Vista previa al compartir el enlace (Open Graph) y fuentes en woff2.
- **Acceso rediseñado** con la estética de la landing.
- **Mi perfil** ordenado por bloques y retoques de diseño en toda la app.
- **Seguridad de la web.**
  - CSP completa en `web/_headers`: scripts propios sin código en línea (`web/arranque.js`), conexiones solo a Supabase, `Permissions-Policy`.
  - Probada con la política activa en local y en producción, sin violaciones.
- **Direcciones profesionales.**
  - `/` es siempre la landing; cada pantalla tiene su dirección limpia (`/entrar`, `/alta`, `/temporadas`, `/temporada/<id>/<sección>`, `/mi-perfil`, `/unirse/<código>`) y su título de pestaña.
  - Al recargar se vuelve a la misma pantalla; los enlaces antiguos con almohadilla se reenvían.
  - Correos, avisos y vuelta de Stripe abren la app. Para ello se redesplegaron las 10 Edge Functions.
- **Registro.** Los errores de correo y contraseña ya no salen al escribir el nombre, solo tras intentar enviar.
- **Salidas.** El logo vuelve a la landing; «Volver a mis temporadas» si una temporada ya no está disponible.
- **Pruebas.**
  - Batería de Playwright con 28 recorridos en escritorio y móvil: recarga, atrás, enlaces profundos sin sesión, enlaces antiguos, sesión cerrada en otra pestaña e invitaciones.
  - 154 pruebas de widget en verde.
- **Incidente en producción, corregido en minutos.** Unas reglas de `_redirects` hacían que Pages redirigiera `/entrar` a la raíz. Se quitaron: el modo SPA ya sirve todas las rutas.
- **Pendiente:** probar en producción con una sesión real (secciones, recarga, Mi perfil, cerrar sesión) y un pago de prueba que vuelva a Tesorería.

## Revisión a fondo · 11/12 (a petición del usuario)

- **Comprobado:** `flutter analyze` sin avisos, 154 pruebas de widget, 15 de Deno, las de SQL y los dos recorridos reales de la demo (`-Probar`). Registros de producción de 24 horas: un solo 503 de `recordatorios`; desde entonces, 200 cada 15 minutos. Resend: entregas correctas. El CSV exportado cuadra.
- **Corregido en la app:**
  - con el acta guardada ya no salen «Voy» y «No voy» (el servidor rechazaba el cambio), con su prueba;
  - «Nuevo cobro» pasa de diálogo a panel, como el resto de formularios.
- **Corregido en la base de datos:** índices para tres claves ajenas (`20261211090000_indices_y_search_path.sql`). El `search_path` de las cuatro funciones de la agenda se fijó primero y se quitó después: deshacía la mejora de rendimiento de H-05 (aceptado como H-20).
- **Corregido en la web:** `robots.txt` y `sitemap.xml` propios; fotos de la landing en varias anchuras (Lighthouse móvil: 79 de rendimiento, 100 de accesibilidad y buenas prácticas, 92 de SEO antes del cambio).
- **Demo local:** puertos 44320-44322 y fechas relativas a hoy.
- **Documentación:** recorrido, capturas de la app y de los paneles de Supabase, Resend, Stripe y Google del 11/12. La del formulario de pago de Stripe se mantiene: no ha cambiado.
- **Pendiente de autorización:** aplicar la migración en producción y publicar la web.

## Documentación en PDF · 11/12 (a petición del usuario)

- **Recorrido completo:** `documentacion/RECORRIDO.md` pasa a 24 apartados, de la landing al panel de administración (verificación en dos pasos, lista de espera, acta y MVP, pago con tarjeta y recibo, saldos, reembolsos, caja y archivar), con 36 capturas nuevas.
- **PDF con el logo:** `scripts/documentacion-pdf/generar.mjs` (marked, mermaid y Chrome sin interfaz) genera los tres PDF con portada, fuentes de la app, cabecera y pie, índice con números de página, figuras numeradas y contraportada. Cada página se revisó a ojo hasta dejarla sin fallos.
- **Documentación limpia:** todos los `.md` del repositorio puestos al día y sin referencias académicas; `docs/requisitos.md` describe la app con sus propios nombres.
