# Plan de continuación de Squadra · 26 de noviembre de 2026

**Objetivo.** Dejar la variante «Temporada de Club» lista para instalar, evaluar y demostrar. Después, incorporar asistencia y convocatoria sobre la agenda existente.

**Punto de partida.** La última revisión local registró 92 pruebas de Flutter superadas y dos pruebas de Supabase omitidas. La sesión de Claude del 25 de noviembre documentó el aviso de una cuota de 20 € y la confirmación del pago por el webhook. Quedaron por contrastar los registros finales, el recibo y el movimiento de caja. El árbol local contiene un ajuste al envío por Resend que todavía debe revisarse e incorporarse a Git.

El alcance de la entrega viene del [enunciado, apartados 7 y 8 y variante 4](../../requisitos.md). El [plan general](../../plan.md) conserva el historial de módulos y decisiones.

## Verificación local · 27 de noviembre

Flutter pasó el análisis y 101 pruebas, incluida la tarjeta de jornada con texto al 200 %. Los dos recorridos opcionales contra Supabase se omitieron. La compilación web con la configuración del proyecto terminó correctamente y pasaron las tres pruebas de Node de correo y Stripe con proveedores simulados.

En PostgreSQL 17.12 temporal, `test/supabase/recibo_tarjeta.sql` completó la transacción y la revirtió. Verificó la reapertura de la cuota caducada, un único ingreso de 20 € tras repetir la confirmación y la reserva, el reintento y la aceptación del recibo. Esta ejecución local excluyó la programación de cron y las extensiones de red del servicio alojado.

## Estado de ejecución · 26 de noviembre

**Comprobación posterior con el buzón controlado.** El recordatorio de cuota vencida llegó a la bandeja de entrada a las 10:53 y el recibo del abono histórico de 20 € llegó a spam a las 10:56 (hora de Madrid). La segunda confirmación de ese pago en Supabase devolvió que ya estaba confirmado y se comprobó un único recibo aceptado. El proyecto alojado también envió los dos correos de recuperación con los destinos solicitados para la web y Android.

### Primer ensayo del día

Supabase registra un abono de 2.000 céntimos asociado a Checkout. En el buzón conectado se localizó la notificación de la inscripción. Sigue pendiente confirmar el recibo. Se desplegaron avisos v5, stripe-webhook v6 y recordatorios v5. Se verificaron la reserva, el reintento y el resultado por cargo mediante una transacción revertida. La agenda pasó el recorrido de dos sesiones y el último puesto de la convocatoria se asignó a un solo jugador al escribir dos editores simultáneamente.

La aplicación arrancó en Chrome desde una copia limpia. Pasaron 93 pruebas locales, dos recorridos en Supabase real y el recorrido de agenda en Chrome con capitana y jugador. El cron respondió HTTP 200. La confirmación de correo de Auth seguía desactivada al consultarla. Quedan la recuperación en web y Android, la comprobación de proveedores y un ensayo visual de todo el guion de entrega.

## 1. Cerrar el cobro con tarjeta y los correos

- [ ] Localizar el pago de prueba de 20 € del 25 de noviembre y relacionar la sesión de Checkout con el evento recibido, el pago confirmado, el movimiento de caja y el recibo. Anotar qué se puede acreditar con los registros disponibles.
- Por decisión del usuario el 26/11, se conservan las claves de prueba actuales de Stripe y Resend.
- [x] Revisar el cambio local en `supabase/functions/_compartido/servidor.ts`. Probar una cuota cuyo asunto contiene «20,00 €» y un lote donde falle un destinatario. Verificar que se procesa el siguiente, incorporar el cambio a Git y comprobar qué versión usan las funciones desplegadas.
- [ ] Usar una cuota de prueba para verificar el flujo con la configuración vigente. Comprobar el remitente y la recepción en una segunda dirección controlada. Reenviar el mismo evento desde Stripe en modo prueba y contrastar la caja antes y después. Comprobar también que una sesión caducada libera la cuota para volver a pagar.

**Cierre.** Una cuota pagada, un único abono por su importe y un recibo recibido. Registrar el resultado en T2 y T5 de `docs/plan.md`, junto con cualquier limitación del dominio de correo.

## 2. Hacer fiables los recordatorios de cuotas vencidas

- [x] Reproducir el fallo con un remitente simulado y una cuota vencida. La implementación anterior de `privado.recordatorios_vencidos()` escribía `recordado_el` antes de conocer el resultado del envío. La prueba debe detectar que, tras un fallo, el cargo desaparece del siguiente intento.
- [x] Añadir una migración en `supabase/migrations/` para reservar el cargo durante el envío y confirmar la entrega aceptada por el proveedor. Recuperar reservas abandonadas. Conservar los cargos que ya figuran como recordados y volver a comprobar que el cargo sigue pendiente antes del reintento.
- [x] Adaptar `supabase/functions/recordatorios/index.ts` y el envío compartido para registrar el resultado por cargo. Usar una clave de idempotencia estable por cargo también al cambiar de día. Si se desconoce el resultado de un envío y ha vencido la deduplicación del proveedor, reconciliarlo antes de reenviar.
- [x] Probar un fallo seguido de éxito, dos ejecuciones simultáneas, un lote con éxito parcial y una cuota pagada antes del reintento. El cron procesó la cuota de prueba y el recordatorio llegó a la bandeja de entrada del destinatario controlado a las 10:53 (Madrid).

**Cierre.** El fallo se recupera, el destinatario recibe un solo aviso en los casos probados y una cuota pagada sale de los pendientes. Actualizar T8 con la prueba realizada.

## 3. Preparar y ensayar la entrega

Esta fase puede empezar mientras se espera acceso a Stripe o al dominio de correo.

- [x] Sustituir el README inicial por instrucciones verificadas para configurar Flutter y Supabase, aplicar migraciones, preparar las cuentas, la temporada y los documentos de demo, arrancar la app y ejecutar las pruebas. Incluir un esquema breve de relaciones, roles, permisos de Storage y sincronización.
- [ ] Seguir el README desde una copia limpia. Comprobar el alta con confirmación de correo y la recuperación en web y Android, incluidas las redirecciones previstas. Verificar que cada cuenta de demo puede abrir la temporada que le corresponde.
- [x] Ejecutar `flutter analyze`, `flutter test` y `flutter build web` con la configuración del proyecto. En PowerShell, activar `$env:SQUADRA_SUPABASE='1'` y ejecutar `flutter test test/supabase` en el entorno de pruebas. Registrar los resultados, incluida la escritura denegada al lector y la privacidad de documentos.
- [ ] Ensayar el guion con dos sesiones abiertas. Crear una temporada y aceptar una invitación. Cambiar el pabellón como capitana y verlo como jugador. Registrar 10 € entre tres y reabrir el gasto para comprobar 3,34 / 3,33 / 3,33 €. Mostrar el balance, abrir un documento como miembro y comprobar la denegación con la cuenta ajena.
- [ ] Identificar el commit que se ha ensayado y comprobar que el repositorio de entrega contiene esa revisión, las migraciones, el README y la semilla. La última inspección situaba la rama local 91 commits por delante de la referencia remota guardada.

**Cierre.** Otra persona puede arrancar el proyecto con el README y repetir la demo usando el repositorio entregado. Aquí queda el corte de entrega aunque el módulo siguiente siga pendiente.

## 4. Incorporar asistencia y convocatoria

- [x] **Asistencia.** Añadir una migración con una respuesta por actividad y miembro. Permitir que un jugador marque o cambie su propio «Voy / No voy» en partidos y entrenamientos. Distinguir a quien aún no ha respondido. Validar membresía, tipo de actividad y temporada activa dentro de la escritura.
- [x] **Agenda.** Extender `lib/agenda/servicio_agenda.dart` y `lib/agenda/panel_agenda.dart` para mostrar la respuesta propia y el recuento al capitán. Reutilizar la revisión de agenda para que el cambio llegue a la segunda sesión.
- [x] **Convocatoria por partido.** Permitir al responsable y a los editores seleccionar hasta 14 miembros por encuentro. Guardar esa selección por partido, independientemente de la alineación habitual de la plantilla. Validar el límite en la base de datos incluso con dos editores simultáneos.
- [x] **Aceptación.** Ampliar `test/agenda/recorrido_agenda_test.dart` y `test/supabase/recorrido_real_test.dart`. Comprobar el cambio de respuesta en dos sesiones, el recuento sin duplicados, el rechazo del jugador número 15 y la consulta de una temporada archivada con las escrituras bloqueadas.

**Cierre.** Un jugador responde desde el móvil, el capitán ve el cambio sin recargar y puede cerrar la lista de ese partido respetando el límite.
