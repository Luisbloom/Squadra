# Squadra

Aplicación Flutter para coordinar una temporada de fútbol sala en Android y web. Incluye invitaciones y roles, agenda en directo, asistencia, convocatorias, cuotas, caja del equipo y documentos privados.

## Arrancar la aplicación

1. Instala Flutter con Dart compatible con `^3.13.7` y comprueba el entorno con `flutter doctor`. Para web necesitas Chrome. Para Android, un emulador o dispositivo reconocido por `flutter devices`.
2. En la raíz del repositorio ejecuta `flutter pub get`. Copia [`configuracion/.env.example`](configuracion/.env.example) como `configuracion/.env` y rellénalo con los datos públicos de tu proyecto Supabase.

```dotenv
SUPABASE_URL=https://TU_REFERENCIA.supabase.co
SUPABASE_PUBLISHABLE_KEY=TU_CLAVE_PUBLICABLE
```

3. Arranca la web o elige el identificador del dispositivo Android.

```powershell
flutter run -d chrome --web-port=5301 --dart-define-from-file=configuracion/.env
flutter run -d ID_ANDROID --dart-define-from-file=configuracion/.env
```

### Dónde van las claves

| Archivo | Qué guarda | ¿En Git? |
|---|---|---|
| `configuracion/.env` | URL y clave **publicable** de Supabase para compilar la app | No (plantilla: `configuracion/.env.example`) |
| `supabase/functions/.env` | Secretos de las Edge Functions: `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `RESEND_API_KEY`, `RESEND_FROM` | No (plantilla: `supabase/functions/.env.example`) |
| `configuracion/cuentas_prueba.json` | Contraseña de las cuentas de prueba para los recorridos contra Supabase | No |
| `android/key.properties` y `android/*.jks` | Firma de publicación de Android | No |

Los secretos llegan a producción con `supabase secrets set --env-file supabase/functions/.env`. Supabase no deja volver a leerlos: en Edge Functions → Secrets solo muestra su huella SHA-256, que sirve para comprobar que el `.env` local coincide.

## Demo reproducible en este ordenador

Arranca Docker Desktop, instala la CLI de Supabase 3 y ejecuta estos comandos en PowerShell desde la raíz del repositorio.

```powershell
flutter pub get
./scripts/demo-local.ps1 -Probar
flutter run -d chrome --web-port=5301 --dart-define-from-file=.dart_tool/demo-local/.env
```

El script crea un Supabase independiente llamado `squadra-demo-local`, aplica las migraciones, carga los tres equipos de muestra y comprueba el acceso de siete cuentas. La API está en el puerto 44321 y PostgreSQL en el 44322 (fuera del rango 49152-65535, que Windows puede reservarse al reiniciar). El script regenera los datos de las **tres temporadas locales de demo** cada vez que se ejecuta. Guarda la contraseña de esas cuentas en `.dart_tool/demo-local/cuentas_prueba.json`. Para preparar solo los datos, ejecuta el script sin opciones.

Con `-Probar` también ejecuta todos los archivos SQL de `test/supabase` y los dos recorridos de servicios Flutter. Con Chrome y el ChromeDriver de la misma versión, usa `./scripts/demo-local.ps1 -Chrome -ChromeDriver RUTA_AL_EJECUTABLE` para añadir los recorridos de agenda y foto de perfil. Puedes indicar la ruta al ejecutable de la CLI con `-Supabase`. Para detener los servicios y conservar los datos ejecuta `supabase stop --workdir .dart_tool/demo-local`.

## Preparar un Supabase de pruebas alojado desde cero

En un proyecto nuevo, habilita Auth por correo y su confirmación. En Authentication → URL Configuration pon como Site URL la dirección pública de la web (`https://squadra.lmpablos.com/`) y añade esa misma, `http://localhost:5301/` y `squadra://auth/callback` a las redirecciones permitidas. La app pide que el enlace de alta o recuperación vuelva a la dirección desde la que se abrió; si no está permitida, Supabase usa la Site URL. En una copia limpia del repositorio, ejecuta `supabase login` y `supabase link --project-ref TU_REFERENCIA`. Las migraciones de `supabase/migrations/` se aplican en orden con `supabase db push`.

Antes de aplicar las migraciones a un proyecto nuevo, sustituye la referencia del proyecto **en la URL del cron** de `20261125081938_recordatorios_diarios.sql` en esa copia de instalación. El cron usa Vault, pg_net y pg_cron. Comprueba en Database → Publications que `public.temporadas` está en `supabase_realtime`.

Para pagos y avisos copia [la plantilla de Edge Functions](supabase/functions/.env.example) como `supabase/functions/.env`, rellénala y súbela con `supabase secrets set --env-file supabase/functions/.env`. En Resend verifica el dominio del remitente para usar una segunda dirección. En Stripe usa el modo de prueba, registra el endpoint `https://TU_REFERENCIA.supabase.co/functions/v1/stripe-webhook` y habilita `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` y `checkout.session.expired`. Guarda el secreto de firma de ese endpoint en Supabase. Despliega las funciones desde la raíz del repositorio. Cada una comprueba la sesión, la firma de Stripe, el secreto del cron o el token privado del calendario en su propio código.

Para los avisos push genera las claves VAPID con `deno run supabase/functions/push/generar_claves.ts`. La primera línea (`SQUADRA_VAPID_JWK`) va al `.env` de las funciones; la segunda es un `insert` con la clave pública que se ejecuta en el SQL Editor. Hasta entonces el interruptor de Mi perfil dice que los avisos aún no están configurados.

Para los avisos en la APK hace falta un proyecto de Firebase con la app `com.lmpablos.squadra`. Su `google-services.json` va a `android/app/` (no se sube a git; sin él la APK compila sin avisos). La clave de su cuenta de servicio se guarda como secreto `FIREBASE_SERVICE_ACCOUNT` (el JSON en una línea, con `project_id`, `client_email` y `private_key`).

```powershell
foreach ($funcion in 'avisos','pagar-con-tarjeta','stripe-webhook','recordatorios','calendario','push','eliminar-cuenta','recibo') {
    supabase functions deploy $funcion --no-verify-jwt
    if ($LASTEXITCODE -ne 0) { throw "Falló el despliegue de $funcion" }
}
```

Al actualizar una instalación anterior, publica las migraciones de cuotas y de cobros exclusivos por Stripe, las funciones y la app en la misma ventana de actualización. Los clientes antiguos necesitan actualizarse para enviar el importe que vio el jugador. Si una reserva de tarjeta anterior quedó sin identificador de sesión, contrasta su identificador de pago con los registros de Stripe antes de resolverla. Una reserva incierta se mantiene bloqueada para evitar un segundo cobro.

### Cuentas, temporada y documentos de demo

En el SQL Editor del **proyecto de pruebas**, ejecuta los scripts de [supabase/demo](supabase/demo) en este orden.

1. En una copia local de `cuentas.sql` sustituye `CLAVE_DE_PRUEBA` por la contraseña de demo. Crea a Lucía (responsable), Ana (capitana), Marcos (jugador) y Nora (cuenta ajena), además de las cuentas de integración. Sus direcciones figuran en el propio script.
2. Ejecuta `semilla.sql`. Recrea las tres temporadas de demo y sus datos. Si ya subiste documentos a esas temporadas, retíralos desde la app antes de reiniciar. Si hay una reserva de tarjeta pendiente, espera a que Stripe comunique su confirmación o caducidad.
3. Ejecuta `relleno.sql` y después `cuotas.sql`. Comprueba la carga inicial con [la prueba de la demo](test/supabase/demo.sql). Para repetir un ensayo desde cero, repite los pasos 2 y 3.
4. Entra como Lucía en la Liga de invierno → Documentos y sube, por ejemplo, `recursos/imagenes/pabellon.jpg` con el título «Pabellón municipal». La app creará tanto el archivo privado como su ficha.

| Caso | Qué comprobar en la demo recién cargada |
|---|---|
| Equipo y permisos | La liga tiene 14 miembros. Lucía administra, Ana es capitana, Javi entrena y Marcos juega. Nora queda fuera. |
| Agenda | La liga tiene seis actividades. En el partido contra Los Rosales hay cuatro convocados que han marcado «Voy». Rubén indicó que no va. El siguiente partido empieza sin lista. |
| Otras temporadas | Ana administra el Torneo de Navidad y puede crear su primera actividad. La Liga de verano está archivada y conserva la final de agosto. |
| Cobros individuales | Hay doce cuotas mensuales de 15 €, dos cargos de equipación de 17,50 € y 22 €, y una inscripción vencida de 20 €. Marcos ve tres cargos por un total de 57 €. |
| Caja y Stripe | La caja empieza en 0 € y faltan 239,50 € por cobrar. Si Marcos paga su inscripción de 20 € en Stripe de prueba, quedan 219,50 € pendientes y entran exactamente 20 € en caja. |

Las direcciones de demo terminan en `.test`. Para comprobar la entrega del recibo utiliza una cuenta con un buzón de prueba que controles. Los fallos de correo, el reenvío del evento firmado, la caducidad de Checkout y la recuperación de la reserva tienen pruebas independientes.

## Datos, permisos y sincronización

Documentación completa de la app, con capturas (pantallas, permisos, modelo de datos, Supabase, Google, Stripe y Resend): [documentacion/DOCUMENTACION.md](documentacion/DOCUMENTACION.md). Cómo se ha usado la IA en el proyecto: [documentacion/BITACORA_IA.md](documentacion/BITACORA_IA.md). Recorrido de uso paso a paso, solo con texto y capturas: [documentacion/RECORRIDO.md](documentacion/RECORRIDO.md) ([PDF](documentacion/RECORRIDO.pdf)).

### Esquema del modelo

```mermaid
erDiagram
    perfiles ||--o{ miembros : "es miembro"
    temporadas ||--o{ miembros : tiene
    temporadas ||--o{ invitaciones : emite
    temporadas ||--o{ actividades : programa
    actividades ||--o{ asistencias : recoge
    temporadas ||--o{ gastos : registra
    gastos ||--o{ repartos : "se reparte en"
    temporadas ||--o{ cuotas : cobra
    cuotas ||--o{ pagos : recibe
    temporadas ||--o{ fichas_documentos : guarda
```

| Enunciado | Squadra | Restricciones clave |
|---|---|---|
| `profiles` | `perfiles` | Una fila por cuenta de Auth |
| `trips` | `temporadas` | `archivada_el`; cambiar fechas falla si deja actividades fuera |
| `trip_members` | `miembros` | PK (`temporada_id`, `usuario_id`): nadie es miembro dos veces |
| `trip_invitations` | `invitaciones` | Caducan a los 7 días; usada y revocada son excluyentes |
| `activities` | `actividades` | El autor debe ser miembro (FK compuesta) |
| `expenses` | `gastos` | Autor y pagador deben ser miembros de la misma temporada (FK compuestas) |
| `expense_splits` | `repartos` | PK (`gasto_id`, `usuario_id`) y `orden` único; cada participante es miembro de la temporada del gasto |
| `trip_documents` | `fichas_documentos` | Archivo en el bucket privado `documentos-temporada` |

Importes en céntimos enteros. Crear temporada, aceptar invitación y guardar gasto con reparto son funciones transaccionales de PostgreSQL. El detalle, con la tesorería, está en [DOCUMENTACION.md](documentacion/DOCUMENTACION.md#5-modelo-de-datos).

Una temporada tiene miembros, actividades, gastos, cuotas y documentos. La membresía vincula cada perfil con un cargo. El responsable administra el equipo, el entrenador y el capitán editan contenido y el jugador consulta y responde a sus propias convocatorias de asistencia. Archivar conserva las lecturas y bloquea las escrituras.

Cada actividad tiene una respuesta de asistencia por miembro y una selección de hasta 14 convocados por partido. El responsable marca la cuota de cada miembro. El jugador autoriza el importe exacto en Stripe Checkout. Cuando llega el evento firmado de pago completado, Squadra confirma la cuota, actualiza la caja y programa el recibo. La caja y los movimientos anteriores son de consulta. La base valida las escrituras mediante funciones transaccionales y aplica RLS a las lecturas. Los documentos se abren mediante enlaces firmados del bucket privado. Agenda y tesorería observan revisiones de la temporada por Realtime y vuelven a consultar los datos autorizados. Si la revisión dice qué actividad cambió y no se ha perdido ningún aviso, la agenda relee solo esa actividad.

En Plantilla, «Equipo completo» muestra la lista de integrantes. En «Próximo partido», el responsable, el entrenador y el capitán pueden colocar a los convocados en la pista o el banquillo. Cada encuentro conserva sus puestos. Inicio muestra la convocatoria del próximo partido o, mientras esté pendiente, la del último encuentro jugado con convocados. Si todavía no hay ninguna, muestra el escudo y el número de integrantes con acceso a «Equipo completo».

## Pruebas y compilación

```powershell
flutter analyze
flutter test
flutter build web --dart-define-from-file=configuracion/.env
node --experimental-transform-types --test test/correo/*.test.mjs
cd supabase/functions; deno test --allow-all calendario push _compartido; cd ../..
```

La orden de Node (versión 24) prueba el correo y la entrega repetida de un evento firmado con proveedores simulados. La de Deno prueba el calendario .ics, el cifrado de Web Push, la firma de FCM y el recibo en PDF. En el SQL Editor del proyecto de pruebas, `test/supabase/recibo_tarjeta.sql` verifica que al caducar una sesión se puede volver a pagar y que la segunda confirmación conserva un único abono y recibo. La prueba revierte su transacción. Para los dos recorridos contra Supabase, crea `configuracion/cuentas_prueba.json` con la contraseña elegida en el paso de cuentas.

```json
{
  "clave": "CONTRASEÑA_DE_DEMO",
  "ajena": "nora@squadra.test",
  "prueba": {
    "responsable": "prueba.responsable@squadra.test",
    "capitana": "prueba.capitana@squadra.test",
    "jugador": "prueba.jugador@squadra.test"
  }
}
```

```powershell
$env:SQUADRA_SUPABASE = '1'
flutter test test/supabase --reporter expanded
Remove-Item Env:SQUADRA_SUPABASE
```

Estos recorridos crean y archivan sus propias temporadas. Comprueban Realtime, pagos, permisos, lectura de documentos y descargas desde una cuenta ajena.

Cada pasada crea 4 temporadas y una cuenta solo puede crear 5 al día, así que contra el proyecto real solo se pueden pasar una vez al día. Para repetirlos, pásalos contra la pila local con `SQUADRA_CONFIG_PRUEBAS=.dart_tool/demo-local`.

## Textos legales y borrado de cuenta

Los textos legales son páginas estáticas en [`web/legal/`](web/legal/) y se publican con la web en `https://squadra.lmpablos.com/legal/`: privacidad, términos, aviso legal, cookies y cómo eliminar la cuenta. Se pueden leer sin iniciar sesión. El registro exige marcar «Tengo 14 años o más y acepto…». Desde «Mi perfil», la Edge Function `eliminar-cuenta` borra los archivos con la API de Storage y después llama a `eliminar_cuenta`, que borra lo personal y anonimiza lo que comparten los equipos. Los movimientos de tesorería se conservan para que los saldos no cambien. Un responsable cede antes su cargo desde el panel del equipo, también en una temporada archivada. El detalle está en [`docs/legal/PLAN.md`](docs/legal/PLAN.md) y la prueba, en [`test/supabase/eliminar_cuenta.sql`](test/supabase/eliminar_cuenta.sql).

## Ramas

1. Cada cambio sale de `preproduccion` en una rama propia y vuelve a `preproduccion` con un PR.
2. Lo que se publica en producción se prueba antes en `preproduccion`.
3. A `main` solo se llega con un PR de `preproduccion` a `main`. Una comprobación de GitHub marca en rojo cualquier otro origen.

Para que git no deje subir directo a `main`, ejecuta una vez en cada clon: `git config core.hooksPath .githooks`.

La auditoría completa (seguridad, carga, concurrencia y costes) está en [`docs/audit-360/`](docs/audit-360/AUDIT_360.md), y las pruebas de carga en [`tests/performance/`](tests/performance/README.md).

### Recordatorios con resultado incierto

El cron de Supabase procesa lotes de 25 desde las 08:00 UTC cada 15 minutos hasta las 22:45 UTC. Los cargos que nunca se han intentado y los intentos más antiguos tienen prioridad. Un rechazo permite reintentar y el proveedor recibe la misma clave por cargo. Si pasan 23 horas desde un resultado incierto, el envío queda pendiente de revisión.

En el SQL Editor, esta consulta identifica las reservas que requieren conciliación.

```sql
select cuota_id, usuario_id, primer_intento_aviso
from public.cargos_cuota
where recordado_el is null and primer_intento_aviso <= now() - interval '23 hours';
```

Busca el mensaje en los registros de Resend por destinatario, asunto y hora. Si fue aceptado, registra la fecha de aceptación en `recordado_el`. Si el proveedor confirma que nunca lo aceptó, restablece `primer_intento_aviso`, `reserva_aviso` y `reservado_el` a NULL únicamente para esa pareja de cuota y usuario. Mantén pendiente cualquier caso que siga sin poder determinarse.

El mismo cron reintenta los recibos de tarjeta que quedaron pendientes después de confirmar el pago. En `privado.recibos_tarjeta` hay un recibo por pago y se conserva su contenido original. Si `aceptado_el` está vacío y `primer_intento` tiene más de 23 horas, contrasta ese recibo con el registro de Resend antes de reanudar el envío. La aceptación del proveedor y la llegada a la bandeja de entrada se comprueban por separado.

### Ensayo de agenda en Chrome

`integration_test/agenda_test.dart` abre la ficha del jugador mientras la capitana crea, modifica y elimina un entrenamiento. Usa ChromeDriver de la misma versión que Chrome. Arráncalo en una terminal con `chromedriver --port=4444`. En una copia temporal de pruebas, prepara un JSON local con las claves públicas de `configuracion/.env` y los campos `AGENDA_TEMPORADA_ID`, `AGENDA_CORREO_CAPITANA`, `AGENDA_CLAVE_CAPITANA`, `AGENDA_CORREO_JUGADOR` y `AGENDA_CLAVE_JUGADOR`. Para la Liga de invierno el identificador es `d0000000-0000-4000-8000-000000000001`.

```powershell
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/agenda_test.dart -d web-server --browser-name=chrome --driver-port=4444 --headless --dart-define-from-file=RUTA_JSON_DE_PRUEBA
```

Esta compilación incorpora las credenciales de prueba. Elimina la copia temporal al terminar y usa la compilación normal de `lib/main.dart` para la entrega.

## Guion de demostración

1. Abre la app en dos perfiles de navegador independientes. Como Lucía, crea una temporada, invita a Ana como capitana y acepta la invitación en la segunda sesión. Incorpora también a tres jugadores si vas a reproducir el ejemplo de reparto entre tres. Para un ensayo rápido, la Liga de invierno de la semilla ya tiene jugadores suficientes.
2. Deja abierta la Agenda de un jugador. En la segunda sesión, la capitana crea un entrenamiento y después cambia el pabellón y la dirección. El jugador verá la nueva ubicación sin recargar. Desde el entrenamiento puede abrir Google Maps para consultar la ruta.
3. Para ensayar con las mismas dos sesiones, el responsable puede cambiar el cargo de Ana a entrenadora después de la prueba de Agenda. Desde la cuenta con ese cargo, abre Gastos en la temporada activa. Registra, por ejemplo, 10 € de material a partes iguales entre tres jugadores. Selecciónalos en el orden en que quieres asignar los céntimos sobrantes. Guarda y vuelve a abrir el gasto. El detalle debe mostrar 3,34 € para el primero y 3,33 € para cada uno de los otros dos. Puedes repetirlo con otro importe y otros miembros.
4. Para demostrar también los cobros, el responsable crea una cuota de 10 € por jugador para Ana y Marcos. Desde cada cuenta, abre su cuota y completa Checkout en modo de prueba. En Tesorería comprueba que ambas cuotas figuran pagadas, que la caja ha sumado exactamente 20 € y que cada jugador recibe un único recibo.
5. Abre el documento de demo desde una cuenta miembro. Entra como Nora y comprueba que esa temporada no aparece. El segundo recorrido de integración comprueba además la denegación de descarga y firma de enlaces con esa cuenta.
6. Ampliación (opcional): con la convocatoria de un partido llena, un jugador marca «Voy» y queda en la lista de espera; cuando un convocado marca «No voy», el primero en espera entra y recibe el aviso push. En un partido ya jugado, la capitana rellena el acta, los convocados votan al MVP y, al cerrar la votación, la carta del ganador pasa a oro.
7. Archiva la temporada de la demostración y verifica que la agenda y el balance siguen disponibles para consulta.

[Enunciado y criterios de aceptación](docs/requisitos.md) · [Estado del proyecto](docs/plan.md)
