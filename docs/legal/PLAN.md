# Plan: parte legal de Squadra

Estado: **terminado y en producción** (2026-12-04). La migración y la función `eliminar-cuenta` están desplegadas y probadas, la web está publicada con `web/legal/`, y hay una APK nueva. La rama `legal` se fusionó en `preproduccion` (PR #2) y de ahí pasó a `main` (PR #1).

## Decisiones del usuario

- **Titular:** proyecto académico, sin actividad comercial. No hay razón social ni NIF. Se identifica como «el autor del proyecto», con un correo de contacto.
- **Edad mínima: 14 años.** Es la edad del consentimiento digital en España (art. 7 LOPDGDD). Un menor de 14 necesita que su padre, madre o tutor gestione la cuenta.
- **Contacto:** `privacidad@avisos.lmpablos.com`. El buzón recibe correo desde el 2026-12-04 (ver abajo). La dirección está en una sola constante para poder cambiarla.
- **Borrar la cuenta** desde «Mi cuenta». Lo exige el derecho de supresión del RGPD.

## Skills

Instaladas con `find-skills`. Antes de instalarlas comprobé que solo tienen texto y que lo instalado coincide con lo revisado.
- `privacy-policy` de phuryn/pm-skills: 4.100 instalaciones y 28.000★.
- `terms-of-service` de shawnpang/startup-founder-skills: 462 instalaciones y 400★.
- Descartada: `gdpr-dsgvo-expert`. Ejecuta scripts de Python sin auditar y está orientada a la ley alemana.

## Datos que trata Squadra (inventario hecho)

| Dato | Dónde | Para qué |
|---|---|---|
| Correo, contraseña (cifrada), acceso con Google | Supabase Auth | Cuenta |
| Nombre visible y foto | `perfiles` y Storage | Plantilla y carta |
| Equipo: cargo, dorsal, posición y puesto | `miembros` | Gestión del equipo |
| Asistencia, convocatoria, estadísticas y votos MVP | `asistencias`, `estadisticas_partido`, `votos_mvp` | Agenda y partidos |
| Gastos, cuotas, pagos y caja | Tesorería | Cuentas del equipo |
| Pago con tarjeta | Stripe (Squadra no guarda la tarjeta) | Pagar cuotas |
| Documentos | Bucket privado | Reglamento, recibos, reservas |
| Dispositivo para avisos | `privado.dispositivos_push` + FCM, Mozilla y Apple | Avisos |
| Correos | Resend | Invitaciones, cuotas y recibos |
| Enlace del calendario | `calendarios` | Suscripción `.ics` |

- **Encargados del tratamiento:**
  - Supabase: datos en AWS, **eu-west-1 (Irlanda)**.
  - Cloudflare Pages: la web.
  - Stripe, Resend y Google (Firebase y acceso con Google). Puede haber transferencias a EE. UU. bajo el Marco de Privacidad UE-EE. UU. o cláusulas contractuales tipo.
- **Sin analítica ni publicidad.** La web solo guarda la sesión en `localStorage`. Es técnicamente necesario y por eso **no hace falta banner de cookies**; basta la política de cookies informativa.

## Decisiones al implementar (2026-12-04)

- **Ceder el cargo de responsable.** Squadra no tenía forma de hacerlo y sin ella un responsable con equipo nunca podría borrar su cuenta. El usuario eligió añadirla: función `ceder_responsable` (intercambia los cargos) y botón en el panel del equipo. Funciona también en temporadas archivadas.
- **Archivos.** Supabase no borra los bytes de un archivo si se elimina por SQL. Por eso el borrado pasa por la Edge Function `eliminar-cuenta`: primero `eliminar_cuenta(usuario, comprobar => true)` rechaza si hay que ceder el cargo y devuelve los archivos. Después la función los borra con la API de Storage. Por último, `eliminar_cuenta(usuario, false)` borra y anonimiza en una transacción. Solo `service_role` puede llamar a la función SQL.
- **`auth.users`:** si tras borrar las temporadas en solitario no le queda ningún equipo, la fila se borra entera. Si no, se conserva anonimizada para mantener las claves: sin correo, teléfono, contraseña, metadatos, identidades, sesiones ni factores, y bloqueada (`banned_until`, `deleted_at`). Comprobado contra el Auth local: no puede entrar ni renovar la sesión, el panel de usuarios sigue funcionando y el correo se puede volver a registrar.
- **Asistencias:** se borran las de actividades de hoy en adelante que aún no tienen acta. Los votos y las estadísticas de partidos jugados se conservan (no hay votos de partidos futuros).
- Las invitaciones ya usadas se conservan con el correo sustituido por `<id>@eliminado.invalid`.
- **«Usuario eliminado» en la plantilla:** sigue en sus equipos por la tesorería, marcado con `perfiles.eliminado_el`. La app no lo ofrece para convocar, ni en cobros nuevos, ni en gastos nuevos (en un gasto antiguo donde ya estaba, sí). En el historial de la agenda sale como «Antiguo miembro». En el panel del equipo no tiene acciones. La base de datos es la red de seguridad: rechaza convocarlo y omite sus cargos de cuota (así «Cobrar saldos» no falla).
- **Probado en el Supabase alojado (2026-12-04)** sin dejar cambios: migración y prueba SQL ejecutadas en una transacción que acaba en error forzado. Pasó entera, así que el rol `postgres` puede modificar `auth.*` desde la función. Después se comprobó que no quedó ni la columna, ni las funciones, ni los usuarios de prueba.

## Qué se va a hacer

### 1. Textos legales: páginas estáticas en `web/legal/`

Son accesibles sin iniciar sesión. Squadra no se publica en Google Play (la APK se reparte a mano), así que no hace falta registrar estas URL en ninguna tienda.
- `privacidad.html`: responsable, datos, finalidades, bases legales (contrato e interés legítimo), encargados, transferencias, plazos de conservación, derechos y reclamación ante la AEPD, menores y seguridad.
- `terminos.html`:
  - uso aceptable;
  - contenido del usuario;
  - responsable del equipo frente a sus miembros;
  - pagos mediante Stripe, en modo prueba;
  - servicio académico sin garantías, con los límites que permite la ley de consumo;
  - baja;
  - cambios;
  - ley española.
- `aviso-legal.html`: datos de la LSSI adaptados a un proyecto académico.
- `cookies.html`: solo almacenamiento técnico.
- `eliminar-cuenta.html`: cómo borrar la cuenta desde la app o por correo.

### 2. Dentro de la app

- **Registro:** casilla obligatoria «Tengo 14 años o más y acepto los Términos y la Política de privacidad», con enlaces.
- **Acceso con Google:** texto «Al continuar aceptas…» junto al botón.
- **Mi cuenta:** enlaces a los textos y botón «Eliminar mi cuenta».
- **Tests de widgets:** registrar sin la casilla no deja continuar; los enlaces abren la URL correcta.

### 3. Borrar la cuenta (lo delicado)

Las tablas de tesorería (`pagos`, `gastos`, `repartos`, `cargos_cuota`, `salidas_caja`) apuntan a `miembros` **sin cascada**, y `miembros` apunta a `perfiles`. Borrar a un usuario sin más rompería los saldos de sus compañeros. Por eso:

- **Función `eliminar_cuenta()`** con el patrón de siempre (`public` → `privado`, `security definer`):
  - Si el usuario es el **único responsable** de una temporada que tiene más miembros, **se rechaza** con el mensaje «Pasa el cargo de responsable a otra persona antes de borrar tu cuenta.».
  - **Se borra lo que no afecta a nadie más:**
    - foto (Storage), dispositivos push, enlaces de calendario y avisos enviados;
    - invitaciones pendientes a su correo;
    - asistencias y votos de actividades futuras;
    - las temporadas donde era el único miembro.
  - **Se anonimiza lo que es de todos:**
    - el perfil pasa a «Usuario eliminado» y sin foto;
    - los movimientos de tesorería se conservan, porque los saldos del equipo dependen de ellos y los recibos de pago deben conservarse;
    - en `auth.users` se borran correo, identidades y sesiones, o se elimina la fila si el diseño de claves lo permite. **Hay que decidirlo al implementar.**
  - Prueba SQL nueva: borrado con y sin cargo de responsable, saldos del equipo intactos y sin datos personales tras borrar.
- **En la app:** confirmación escribiendo «ELIMINAR», cierre de sesión y aviso final.
- Migración probada en local. Antes de desplegar, comprobación de que la visibilidad de los demás usuarios no cambia.

### 4. Verificación y despliegue

1. Pasar `dart format`, `flutter analyze`, `flutter test`, las pruebas SQL y `flutter build web`.
2. Abrir un PR de `legal` a `preproduccion`.
3. Desplegar la migración y la web **con permiso del usuario**.
4. Generar una APK nueva.

## Lo que debe hacer el usuario

- ~~Desplegar la migración y la Edge Function `eliminar-cuenta`~~. Hecho el 2026-12-04. Se probó en producción con dos cuentas desechables, que después se borraron: el responsable con equipo recibe el rechazo, una llamada sin sesión da 401, y el jugador queda anonimizado, sin foto en Storage y sin poder entrar ni renovar la sesión.
- ~~Publicar la web y generar la APK~~. Hecho el 2026-12-04, desde `main` (`7ec2058`). Los cinco textos llevan al pie el aviso de proyecto académico: no son asesoramiento jurídico.

- **Buzón de privacidad, gratis con Resend:** `privacidad@avisos.lmpablos.com`. Recepción activada en Resend y registro `MX` `avisos` → `receive-euw1.forge.rmta.net` en IONOS, verificado el 2026-12-04. Los correos se leen en Resend → Emails → Receiving; hay que mirarlo de vez en cuando, porque la ley da un mes para responder. Se decidió no reenviarlos a Gmail para no guardar en producción una clave de Resend de acceso completo.
- Revisar los textos. **No son asesoramiento jurídico.** Antes de abrir Squadra a usuarios reales, o si deja de ser académico, conviene que los revise un profesional. En ese caso habría que añadir titular, NIF y domicilio.
