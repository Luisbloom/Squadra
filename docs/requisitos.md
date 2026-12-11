# Requisitos de Squadra

Squadra organiza la temporada de un equipo de fútbol sala amateur: quién forma parte del equipo, los entrenamientos y partidos, lo que cada uno adelanta de su bolsillo, las cuotas del equipo y los documentos. Se construye con **Flutter** (web y Android) y **Supabase** (Auth, PostgreSQL, Storage, Realtime y Edge Functions), con **Stripe** para los cobros y **Resend** para los correos.

Este documento recoge qué tiene que hacer la app y cómo se comprueba. El estado del trabajo está en [plan.md](plan.md) y la explicación técnica en [la documentación](../documentacion/DOCUMENTACION.md).

## 1. Situación de partida

Lucía lleva un equipo de fútbol sala. Las reservas de pista están en su correo, los horarios se acuerdan en un chat y cada uno apunta lo que paga donde puede. El equipo necesita consultar siempre la versión actual del calendario, saber quién va a cada partido y cuánto ha pagado y cuánto le corresponde a cada uno.

Lucía crea la temporada e invita al equipo. Ana, la capitana, completa la agenda, y Marcos registra lo que paga. Si cambia la hora o el pabellón de un entrenamiento mientras los demás tienen la app abierta, la agenda se actualiza sola. Al acabar, el equipo consulta las cuentas y la temporada queda archivada.

## 2. Objetivos

- Flujos completos con estados de carga, vacío, error y recuperación.
- Un modelo en PostgreSQL con usuarios, temporadas, miembros, actividades, asistencias, gastos, repartos, cuotas, pagos y documentos.
- Permisos por temporada con Row Level Security (RLS), comprobados también con peticiones directas a Supabase.
- Operaciones que dejan varios registros consistentes a la vez, como aceptar una invitación o guardar un gasto con su reparto.
- Varias personas trabajando sobre la misma temporada desde dispositivos distintos.

## 3. Usuarios y permisos

Una cuenta puede estar en varias temporadas, con un cargo distinto en cada una.

| Acción | Responsable | Entrenador o capitán | Jugador |
| --- | --- | --- | --- |
| Consultar la temporada, sus miembros y su contenido | Sí | Sí | Sí |
| Crear actividades, gastos y documentos | Sí | Sí | |
| Editar o eliminar actividades, gastos y documentos | Cualquiera | Los suyos | |
| Responder «Voy» o «No voy» y pagar sus cuotas | Sí | Sí | Sí |
| Gestionar la convocatoria y rellenar el acta | Sí | Sí | |
| Editar los datos de la temporada | Sí | | |
| Crear o revocar invitaciones y cambiar cargos | Sí | | |
| Crear cobros y registrar reembolsos | Sí | | |
| Archivar o reactivar la temporada | Sí | | |

Quien crea la temporada es su responsable. Al invitar se elige jugador, capitán o entrenador. Cualquier miembro, también un jugador, puede figurar en el reparto de un gasto y ver lo que debe sin poder modificar las cuentas.

La app enseña solo las acciones que cada uno puede hacer, y Supabase aplica las mismas reglas aunque alguien modifique la app o use otro cliente.

## 4. Requisitos funcionales

### 4.1. Cuenta y perfil

- Crear una cuenta con correo y contraseña o con Google, iniciar y cerrar sesión y recuperar el acceso por correo. Al crearla se confirma tener 14 años o más y se aceptan los textos legales.
- Verificación en dos pasos opcional, con app de verificación o código por correo.
- Perfil con nombre visible y foto de la carta de jugador. La cuenta se puede eliminar desde la app.
- Con una sesión válida se entra en Mis temporadas. Si la sesión caduca durante una operación, la app lo explica y ofrece volver a entrar. Al cerrar sesión no queda nada de la cuenta anterior.

### 4.2. Temporadas

- Al crear una temporada se indican el nombre, el equipo, la sede, las fechas de inicio y fin y una descripción opcional. Los importes van en euros y las horas en hora local.
- Mis temporadas lista las temporadas en las que participa el usuario, con su cargo, y tiene una sección de archivadas.
- La responsable puede archivar la temporada: los miembros conservan la lectura y ella puede reactivarla. Mientras está archivada se rechaza cualquier escritura, también aceptar invitaciones. No se pueden cambiar las fechas si dejan fuera actividades existentes.

### 4.3. Invitaciones y miembros

- La responsable indica el correo y el cargo. Squadra genera una invitación de un solo uso con un código corto, un enlace y un QR, y la envía por correo.
- Solo puede aceptarla la cuenta del correo invitado. Caduca a los siete días y se puede revocar. La app distingue una invitación caducada, una revocada y una de otra cuenta.
- Aceptar registra la incorporación y el uso de la invitación en una sola operación. Repetirla no duplica al miembro.
- El cambio de cargo se aplica en el siguiente intento de escritura, aunque el otro tenga abierta una pantalla con los permisos anteriores.

### 4.4. Agenda, asistencia y convocatoria

- Actividades de categoría entrenamiento, partido, reunión o desplazamiento, con título, fecha, hora de inicio y, opcionalmente, hora de fin, pabellón, dirección, hora de convocatoria y notas sobre el equipamiento. La fecha debe estar dentro de la temporada y la hora de fin, después de la de inicio.
- La agenda se agrupa por días, se filtra por día y categoría y se actualiza con Supabase Realtime. Al recuperar la conexión vuelve a consultar los datos.
- Cada miembro responde «Voy» o «No voy». En los partidos, quien va entra en la convocatoria hasta 14 plazas y, si está llena, en la lista de espera, que sube sola cuando alguien se da de baja.
- Tras el partido se rellena el acta (resultado, goles y asistencias) y los convocados votan al MVP durante 24 horas.
- La agenda se puede suscribir en el calendario del móvil con un enlace privado.

### 4.5. Gastos compartidos

- Cada gasto tiene concepto, importe positivo, fecha, categoría (alquiler de pista, inscripción, arbitraje, equipaciones, balones, transporte u otros), quién pagó y entre quién se reparte. Quien lo registra puede ser distinto de quien pagó, y todos deben ser de la temporada.
- Reparto a partes iguales, con los céntimos sobrantes de uno en uno según el orden de selección, o personalizado, que solo se guarda si suma el total.
- Los importes se guardan en céntimos. El gasto y su reparto se guardan juntos o no se guarda nada. Un gasto no se edita en silencio: se rectifica y queda el historial.
- El resumen muestra el total y, por miembro, lo pagado, lo que le corresponde y el saldo, con «Debe aportar», «Debe recibir» o «Al día». La suma de saldos es exactamente cero.
- Los gastos se exportan a CSV.

### 4.6. Tesorería

- Todo el dinero pasa por la caja del equipo, nunca entre compañeros.
- La responsable crea cuotas con importe por persona y fecha límite. Cada jugador paga las suyas con tarjeta en Stripe Checkout (modo prueba). El pago solo se confirma con el aviso firmado de Stripe y llega un recibo en PDF por correo.
- Los saldos de gastos se pueden convertir en un cobro, y la responsable registra los reembolsos a quien adelantó dinero.
- La caja muestra lo cobrado, lo gastado, lo pendiente y cada movimiento.

### 4.7. Documentos

- Archivos PDF, JPEG o PNG de hasta 10 MB con título, categoría, autor y fecha, en un bucket privado de Supabase Storage. Solo los miembros de la temporada los abren.
- La subida enseña el progreso. Un documento aparece cuando están guardados el archivo y sus datos; si algo falla a mitad, se puede reintentar sin dejar entradas que apunten a archivos inexistentes.

## 5. Modelo de datos

| Tabla | Qué guarda |
| --- | --- |
| `perfiles` | Nombre visible y foto de cada cuenta |
| `temporadas` | Nombre, equipo, sede, fechas, escudo y archivo |
| `miembros` | Pertenencia a la temporada con cargo, permiso, posición y dorsal |
| `invitaciones` | Código, correo, cargo, caducidad, uso y revocación |
| `actividades`, `asistencias` | Agenda, respuestas, convocatoria y lista de espera |
| `actas`, `estadisticas_partido`, `votos_mvp` | Resultado, goles, asistencias y votos |
| `gastos`, `repartos`, `rectificaciones_gasto` | Gastos, su reparto y su historial |
| `cuotas`, `cargos_cuota`, `pagos`, `salidas_caja` | Cobros, lo que debe cada uno, pagos y salidas de caja |
| `fichas_documentos` | Datos de cada documento |
| `calendarios` | Enlace privado de cada miembro para la agenda |

Una cuenta no puede estar dos veces en la misma temporada ni dos veces en el reparto de un gasto, y quien paga y quienes participan deben ser de la temporada. Crear una temporada con su responsable, aceptar una invitación y guardar un gasto con su reparto son operaciones atómicas en funciones de PostgreSQL que validan permisos y datos.

## 6. Requisitos técnicos

**Flutter**
- La lógica de reparto y saldos se prueba sin interfaz.
- Formularios con validación y mensajes junto al campo.
- Estados de carga, vacío, error y conexión recuperada en los flujos principales.
- Pulsar varias veces un botón no duplica una invitación, un gasto, un pago ni una subida.
- Diseño probado en móvil y escritorio, con formularios usables con el teclado abierto.
- Fechas e importes en formato español.

**Supabase**
- Auth, PostgreSQL, Storage, Realtime y Edge Functions.
- Todo el esquema en migraciones, para levantar el proyecto desde cero.
- RLS en todas las tablas expuestas y políticas de Storage ligadas a la pertenencia a la temporada.
- En la app solo la URL y la clave publicable; las claves secretas viven en Supabase.
- Datos de demostración con una temporada compartida, otra privada y cuentas con cargos distintos.

## 7. Comprobaciones

| Escenario | Resultado esperado |
| --- | --- |
| Lucía crea «Liga de invierno 2026-27» | La temporada aparece en su lista y ella es la responsable. |
| Marcos introduce un código emitido para el correo de Ana | Se rechaza y la invitación sigue disponible para Ana. |
| Ana acepta la invitación desde dos dispositivos casi a la vez | Hay un solo miembro y los dos dispositivos lo muestran. |
| La capitana cambia el pabellón de un entrenamiento | Un jugador con la agenda abierta ve el cambio sin recargar. |
| Un jugador intenta modificar una actividad directamente contra Supabase | Se rechaza y la actividad no cambia. |
| Se reparte un gasto de 10,00 € entre tres personas | Se guardan 3,34 €, 3,33 € y 3,33 € según el orden, también al reabrirlo. |
| Se intenta guardar un gasto de 20,00 € con un reparto de 19,99 € | Se rechaza y no queda nada a medias. |
| Una cuenta ajena intenta descargar un documento | Se rechaza aunque conozca la ruta del archivo. |
| Lucía archiva la temporada mientras Ana edita una actividad | Ana recibe un mensaje al guardar y la agenda no cambia. |
| Un jugador paga una cuota con tarjeta | El pago entra en la caja solo tras el aviso firmado de Stripe y llega el recibo. |
| Un partido tiene la convocatoria llena | Quien marca «Voy» entra en la lista de espera y sube si alguien se da de baja. |

Las pruebas automáticas cubren el cálculo de saldos, el reparto con redondeo, el rechazo de importes incorrectos, las escrituras sin permiso y el acceso a archivos de otra temporada.
