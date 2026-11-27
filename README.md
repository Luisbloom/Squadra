# Squadra

Aplicación Flutter para coordinar una temporada de fútbol sala en Android y web. Incluye invitaciones y roles, agenda en directo, asistencia, convocatorias, gastos compartidos, tesorería y documentos privados.

## Arrancar la aplicación

1. Instala Flutter con Dart compatible con `^3.13.7` y comprueba el entorno con `flutter doctor`. Para web necesitas Chrome. Para Android, un emulador o dispositivo reconocido por `flutter devices`.
2. En la raíz del repositorio ejecuta `flutter pub get`. Crea la carpeta `configuracion` y, dentro, `local.json` con los datos públicos de tu proyecto Supabase.

```json
{
  "SUPABASE_URL": "https://TU_REFERENCIA.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "TU_CLAVE_PUBLICABLE"
}
```

3. Arranca la web o elige el identificador del dispositivo Android.

```powershell
flutter run -d chrome --web-port=5301 --dart-define-from-file=configuracion/local.json
flutter run -d ID_ANDROID --dart-define-from-file=configuracion/local.json
```

## Preparar un Supabase de pruebas desde cero

En un proyecto nuevo, habilita Auth por correo y su confirmación. Añade `http://localhost:5301/` y `squadra://auth/callback` a las redirecciones permitidas. En una copia limpia del repositorio, ejecuta `supabase init`, `supabase login` y `supabase link --project-ref TU_REFERENCIA`. Las migraciones de `supabase/migrations/` se aplican en orden con `supabase db push`.

Antes de aplicar las migraciones a un proyecto nuevo, sustituye la referencia del proyecto **en la URL del cron** de `20261125081938_recordatorios_diarios.sql` en esa copia de instalación. El cron usa Vault, pg_net y pg_cron. Comprueba en Database → Publications que `public.temporadas` está en `supabase_realtime`.

Para pagos y avisos configura los secretos de [la plantilla de Edge Functions](supabase/functions/.env.example) en el panel de Supabase. En Resend verifica el dominio del remitente para usar una segunda dirección. En Stripe usa el modo de prueba, registra el endpoint `https://TU_REFERENCIA.supabase.co/functions/v1/stripe-webhook` y habilita `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` y `checkout.session.expired`. Guarda el secreto de firma de ese endpoint en Supabase. Despliega las funciones desde la raíz del repositorio. Cada una comprueba la sesión, la firma de Stripe o el secreto del cron en su propio código.

```powershell
foreach ($funcion in 'avisos','pagar-con-tarjeta','stripe-webhook','recordatorios') {
    supabase functions deploy $funcion --no-verify-jwt
    if ($LASTEXITCODE -ne 0) { throw "Falló el despliegue de $funcion" }
}
```

### Cuentas, temporada y documentos de demo

En el SQL Editor del **proyecto de pruebas**, ejecuta los scripts de [supabase/demo](supabase/demo) en este orden.

1. En una copia local de `cuentas.sql` sustituye `CLAVE_DE_PRUEBA` por la contraseña de demo. Crea a Lucía (responsable), Ana (capitana), Marcos (jugador) y Nora (cuenta ajena), además de las cuentas de integración. Sus direcciones figuran en el propio script.
2. Ejecuta `semilla.sql` una vez sobre el proyecto recién creado. Prepara la Liga de invierno, otra temporada con distintos permisos y una archivada. El script intenta recrear temporadas con identificadores fijos si se repite.
3. Ejecuta `relleno.sql` y `cuotas.sql` para completar la plantilla y cargar una cuota con pagos de ejemplo.
4. Entra como Lucía en la Liga de invierno → Documentos y sube, por ejemplo, `recursos/imagenes/pabellon.jpg` con el título «Pabellón municipal». La app creará tanto el archivo privado como su ficha.

## Datos, permisos y sincronización

Una temporada tiene miembros, actividades, gastos, cuotas y documentos. La membresía vincula cada perfil con un cargo. El responsable administra el equipo, el entrenador y el capitán editan contenido y el jugador consulta y responde a sus propias convocatorias de asistencia. Archivar conserva las lecturas y bloquea las escrituras.

Cada actividad tiene una respuesta de asistencia por miembro y una selección de hasta 14 convocados por partido. Cada gasto tiene un pagador y repartos en céntimos. La tesorería recoge cobros y devoluciones a través de la caja. La base valida las escrituras mediante funciones transaccionales y aplica RLS a las lecturas. Los documentos se abren mediante enlaces firmados del bucket privado. Agenda y tesorería observan revisiones de la temporada por Realtime y vuelven a consultar los datos autorizados.

## Pruebas y compilación

```powershell
flutter analyze
flutter test
flutter build web --dart-define-from-file=configuracion/local.json
node --experimental-transform-types --test test/correo/*.test.mjs
```

La última orden usa Node 24 para probar el correo y la entrega repetida de un evento firmado con proveedores simulados. En el SQL Editor del proyecto de pruebas, `test/supabase/recibo_tarjeta.sql` verifica que al caducar una sesión se puede volver a pagar y que la segunda confirmación conserva un único abono y recibo. La prueba revierte su transacción. Para los dos recorridos contra Supabase, crea `configuracion/cuentas_prueba.json` con la contraseña elegida en el paso de cuentas.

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

`integration_test/agenda_test.dart` abre la ficha del jugador mientras la capitana crea, modifica y elimina un entrenamiento. Usa ChromeDriver de la misma versión que Chrome. Arráncalo en una terminal con `chromedriver --port=4444`. En una copia temporal de pruebas, prepara un JSON local con las claves públicas de `local.json` y los campos `AGENDA_TEMPORADA_ID`, `AGENDA_CORREO_CAPITANA`, `AGENDA_CLAVE_CAPITANA`, `AGENDA_CORREO_JUGADOR` y `AGENDA_CLAVE_JUGADOR`. Para la Liga de invierno el identificador es `d0000000-0000-4000-8000-000000000001`.

```powershell
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/agenda_test.dart -d web-server --browser-name=chrome --driver-port=4444 --headless --dart-define-from-file=RUTA_JSON_DE_PRUEBA
```

Esta compilación incorpora las credenciales de prueba. Elimina la copia temporal al terminar y usa la compilación normal de `lib/main.dart` para la entrega.

## Guion de demostración

1. Abre la app en dos perfiles de navegador independientes. Como Lucía, crea una temporada, invita a Ana como capitana y acepta la invitación en la segunda sesión. Incorpora a Marcos como jugador.
2. Deja a Marcos con la agenda abierta. En la otra sesión, Ana crea un entrenamiento y cambia su pabellón. Comprueba la nueva ubicación en la sesión de Marcos y su respuesta «Voy» en la de Ana.
3. Desde una cuenta editora registra un gasto de 10,00 € entre tres miembros. Anota el orden de selección, cierra el detalle y vuelve a abrirlo. Deben conservarse 3,34 €, 3,33 € y 3,33 €. En la Liga de invierno con la semilla inicial, los gastos de 120 € y 30 € dejan a Ana, Marcos y Lucía con +80 €, −25 € y −55 €.
4. Abre el documento de demo desde una cuenta miembro. Entra como Nora y comprueba que esa temporada no aparece. El segundo recorrido de integración comprueba además la denegación de descarga y firma de enlaces con esa cuenta.
5. Archiva la temporada de la demostración y verifica que la agenda y el balance siguen disponibles para consulta.

[Enunciado y criterios de aceptación](docs/requisitos.md) · [Estado del proyecto](docs/plan.md)
