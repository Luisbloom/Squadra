# Plan: parte legal de Squadra

Estado: **pendiente de implementar** (2026-12-03). Rama de trabajo: `legal`, que sale de `preproduccion` y vuelve a ella con un PR.

## Decisiones del usuario

- **Titular:** proyecto académico, sin actividad comercial. No hay razón social ni NIF. Se identifica como «el autor del proyecto», con un correo de contacto.
- **Edad mínima: 14 años.** Es la edad del consentimiento digital en España (art. 7 LOPDGDD). Un menor de 14 necesita que su padre, madre o tutor gestione la cuenta.
- **Contacto:** `privacidad@squadra.lmpablos.com`. **Hay que crear ese buzón o redirigirlo en IONOS.** El correo estará en una sola constante para poder cambiarlo.
- **Borrar la cuenta** desde «Mi cuenta». Lo exigen el derecho de supresión del RGPD y Google Play.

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

## Qué se va a hacer

### 1. Textos legales: páginas estáticas en `web/legal/`

Son accesibles sin iniciar sesión. Google Play pide URL pública de privacidad y de borrado.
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
- `eliminar-cuenta.html`: cómo borrar la cuenta desde la app o por correo, para Google Play.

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

- Crear el buzón `privacidad@squadra.lmpablos.com` en IONOS.
- Revisar los textos. **No son asesoramiento jurídico.** Antes de abrir Squadra a usuarios reales, o si deja de ser académico, conviene que los revise un profesional. En ese caso habría que añadir titular, NIF y domicilio.
- En Google Play Console, poner las URL de `privacidad.html` y `eliminar-cuenta.html`.
