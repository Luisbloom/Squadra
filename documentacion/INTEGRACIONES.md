# Cómo está montado Squadra: Supabase, Google, Stripe y Resend

Este documento cuenta, con capturas, cómo se conectó la app con cada servicio y qué ve el usuario en cada paso. Los pasos para instalarlo desde cero están en el [README](../README.md); aquí se explica **qué se hizo y por qué**.

```mermaid
flowchart LR
    App["App Flutter<br/>(web y Android)"]
    subgraph Supabase
        Auth["Auth<br/>correo + Google"]
        DB["PostgreSQL<br/>RLS + funciones"]
        RT["Realtime"]
        ST["Storage<br/>bucket privado"]
        EF["Edge Functions"]
        CR["pg_cron"]
    end
    Google["Google OAuth"]
    Stripe["Stripe Checkout<br/>(modo prueba)"]
    Resend["Resend"]

    App -- "inicio de sesión" --> Auth
    Auth <--> Google
    App -- "lecturas (RLS) y RPC" --> DB
    DB -- "revisión de la temporada" --> RT --> App
    App -- "archivos con enlace firmado" --> ST
    App -- "pagar / avisar" --> EF
    EF --> Stripe
    Stripe -- "webhook firmado" --> EF
    EF --> Resend
    CR -- "recordatorios diarios" --> EF
```

La regla de todo el proyecto: **la app nunca decide nada que importe**. Lee lo que RLS le deja ver y escribe siempre a través de funciones de la base de datos o de Edge Functions, que comprueban permisos, importes y estados en el servidor.

---

## 1. Supabase

### 1.1 Proyecto y claves

Squadra usa un proyecto alojado de Supabase. Las claves se reparten en dos archivos `.env`, los dos fuera de Git y con su plantilla `.env.example` en el repositorio:

- **`configuracion/.env`**: lo único que conoce la app, la URL y la clave **publicable** de Supabase. Se pasa al compilar con `--dart-define-from-file=configuracion/.env`.
- **`supabase/functions/.env`**: los secretos de las Edge Functions (`STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `RESEND_API_KEY`, `RESEND_FROM`). Se suben a producción con `supabase secrets set --env-file supabase/functions/.env`. Nunca llegan a la app.

El secreto del cron vive en Vault, dentro de la base de datos. Supabase no deja volver a leer un secreto: solo muestra su huella SHA-256, y comparándola con `sha256` del valor local se comprueba que el `.env` coincide con producción sin tocarla.

![Secretos de las Edge Functions: solo se ven el nombre y una huella, nunca el valor](capturas/supabase-secretos.jpg)

### 1.2 Base de datos: tablas y migraciones

Todo el esquema está en [`supabase/migrations/`](../supabase/migrations), 36 migraciones aplicadas en orden con `supabase db push`. Así el proyecto se puede reconstruir desde cero y el historial del panel coincide con el repositorio.

| Bloque | Tablas |
|---|---|
| Equipo | `temporadas`, `miembros`, `perfiles`, `invitaciones` |
| Agenda | `actividades`, `asistencias` |
| Dinero | `cuotas`, `cargos_cuota`, `pagos`, `salidas_caja`, `gastos`, `repartos`, `rectificaciones_gasto`, `transferencias` |
| Documentos | `fichas_documentos` + bucket `documentos-temporada` |
| Solo servidor | `privado.preparaciones_checkout`, `privado.recibos_tarjeta` |

![Editor de tablas de Supabase con el esquema public](capturas/supabase-tablas.jpg)

![Historial de migraciones aplicadas en el proyecto](capturas/supabase-migraciones.jpg)

### 1.3 Permisos: RLS para leer, funciones para escribir

- **Lectura:** cada tabla tiene Row Level Security. Un miembro solo ve las filas de las temporadas a las que pertenece; una cuenta ajena no ve nada.
- **Escritura:** no hay permisos de `insert`/`update`/`delete` para el cliente. Cada acción es una función `public.*` que llama a otra `privado.*` con `security definer`. Esa función bloquea la temporada, comprueba el cargo (responsable, entrenador, capitán, jugador), valida importes y estados y escribe en una sola transacción.

Ejemplo: repartir 10,00 € entre tres guarda 3,34 + 3,33 + 3,33, y un reparto que no suma el total se rechaza sin dejar nada a medias.

![Políticas RLS de una tabla en el panel de Supabase](capturas/supabase-rls.jpg)

Lo que ve cada cuenta sale de esas políticas: en «Mis temporadas» solo aparecen las temporadas de las que es miembro, cada una con su cargo, y dentro de una temporada la portada reúne lo que ese cargo puede consultar.

![Mis temporadas: solo las temporadas de la cuenta, con su cargo en cada una](capturas/app-temporadas.jpg)

![Portada de una temporada: próximo partido, equipo, gastos y tesorería](capturas/app-inicio.jpg)

### 1.4 Tiempo real

Las pantallas no se suscriben a cada tabla. Cuando algo cambia, la función que escribe sube un contador de revisión en la fila de la temporada (`revision_agenda`, `revision_tesoreria`). La app escucha esa fila por Realtime y vuelve a pedir los datos que RLS le permite ver. Si se pierde la conexión, la app lo avisa y recarga al volver.

![Agenda de una temporada: próximo partido y respuesta de asistencia; si alguien cambia una actividad, esta pantalla se actualiza sola](capturas/app-agenda.jpg)

### 1.5 Documentos privados

El bucket `documentos-temporada` es privado, con límite de 10 MB y tipos permitidos. Subir un documento son tres pasos: reservar la ficha, subir el archivo y confirmarla. Hasta entonces no aparece en la lista. Para abrirlo se pide un enlace firmado de 60 segundos; una cuenta ajena no puede firmarlo aunque conozca la ruta.

![Buckets privados de Storage: documentos de la temporada y fotos de perfil, con sus límites](capturas/supabase-storage.jpg)

![Documentos de una temporada con un documento de prueba recién subido](capturas/app-documentos.jpg)


### 1.6 Tareas programadas

`pg_cron` lanza la función `recordatorios` cada 15 minutos entre las 08:00 y las 22:45 UTC. El secreto que la autoriza está en Vault, no en el código.

![Trabajo de pg_cron de los recordatorios](capturas/supabase-cron.jpg)

---

## 2. Inicio de sesión con Google

```mermaid
sequenceDiagram
    participant U as Usuario
    participant A as App
    participant S as Supabase Auth
    participant G as Google
    U->>A: «Continuar con Google»
    A->>S: signInWithOAuth(google, redirectTo)
    S->>G: pantalla de consentimiento
    G->>S: código de autorización
    S->>A: vuelve a la web o a squadra://auth/callback con la sesión
    A->>U: Mis temporadas
```

1. **Google Cloud:** un cliente OAuth de tipo «Aplicación web». Su URI de redirección autorizada es la de Supabase: `https://<proyecto>.supabase.co/auth/v1/callback`.
2. **Supabase:** en Authentication → Sign In / Providers se activó Google con el ID y el secreto de ese cliente. En URL Configuration están las direcciones a las que puede volver: la web publicada, `localhost` para desarrollo y `squadra://auth/callback` para Android.
3. **App:** `lib/cuenta/servicio_cuenta.dart` llama a `signInWithOAuth(OAuthProvider.google, redirectTo: …)`. En web vuelve a la misma página; en Android, el `intent-filter` de `AndroidManifest.xml` recoge `squadra://auth/callback`.
4. **Perfil:** dos migraciones (`nombre_google_desde_correo`, `nombre_del_perfil_google`) crean el perfil con el nombre que trae Google, para que la carta de jugador no salga vacía.

El registro con correo sigue disponible, con confirmación por correo y plantillas propias de alta y recuperación (`supabase/templates/`).

![Cliente OAuth en Google Cloud con la URI de Supabase](capturas/google-cliente-oauth.jpg)

![Proveedor Google activado en Supabase](capturas/supabase-google.jpg)

![URL Configuration de Supabase con las redirecciones permitidas](capturas/supabase-redirecciones.jpg)

![Pantalla de acceso de Squadra con «Continuar con Google»](capturas/app-acceso.jpg)

---

## 3. Pagos con Stripe

Stripe se usa en **modo prueba**: las cuotas se pagan con las tarjetas de prueba de Stripe (por ejemplo `4242 4242 4242 4242`) y no se mueve dinero real.

```mermaid
sequenceDiagram
    participant J as Jugador
    participant A as App
    participant F as pagar-con-tarjeta
    participant DB as Base de datos
    participant S as Stripe
    participant W as stripe-webhook
    J->>A: «Pagar con tarjeta» (importe que ve)
    A->>F: cuota + importe esperado
    F->>DB: reserva el pago si el importe coincide
    F->>S: crea la sesión de Checkout (Idempotency-Key)
    S-->>J: página de pago de Stripe
    J->>S: paga
    S->>W: checkout.session.completed (firmado)
    W->>W: comprueba firma HMAC y antigüedad < 5 min
    W->>DB: confirma el pago una sola vez y lo suma a la caja
    W->>W: guarda y envía el recibo (Resend)
```

Decisiones importantes:

- **La app no crea cobros ni marca pagos.** Solo pide una sesión de Checkout. El pago se confirma únicamente cuando llega el evento firmado de Stripe al webhook.
- **Importe comprobado en el servidor:** la app envía el importe que vio el jugador; si la cuota cambió, se rechaza.
- **Sin cobros dobles:** la sesión se crea con una clave de idempotencia por pago, y un evento repetido no vuelve a sumar a la caja ni a enviar el recibo.
- **Caducidad:** si la sesión caduca, el webhook libera la reserva y se puede volver a pagar.
- **Secretos** `STRIPE_SECRET_KEY` y `STRIPE_WEBHOOK_SECRET` en los secretos de las Edge Functions.

En Stripe se registró el endpoint `https://<proyecto>.supabase.co/functions/v1/stripe-webhook` con los eventos `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` y `checkout.session.expired`.

![Tesorería con una cuota de prueba pendiente y el botón «Pagar con tarjeta»](capturas/app-tesoreria.jpg)

![Página de pago de Stripe Checkout en modo prueba](capturas/stripe-checkout.jpg)

![Endpoint del webhook en Stripe y sus eventos](capturas/stripe-webhook.jpg)

![Pago de prueba completado en el panel de Stripe](capturas/stripe-pagos.jpg)

![Edge Functions desplegadas en Supabase](capturas/supabase-funciones.jpg)

---

## 4. Correos con Resend

Squadra envía cuatro tipos de correo, todos desde Edge Functions y con la misma plantilla (`supabase/functions/_compartido/plantilla_correo.ts`):

| Correo | Lo envía | Cuándo |
|---|---|---|
| Invitación | `avisos` | El responsable invita a alguien a la temporada |
| Cuota nueva | `avisos` | Se crea una cuota para los miembros |
| Recordatorio | `recordatorios` (cron) | Una cuota sigue sin pagar |
| Recibo | `stripe-webhook` | Stripe confirma un pago |

- La base de datos decide a quién va cada correo y qué dice; la app solo pide «avisa de esta invitación».
- Cada envío lleva una `Idempotency-Key`, así un reintento no duplica el correo.
- Si Resend falla o no responde, el envío queda pendiente y el cron lo reintenta; la app indica al responsable si el aviso no se pudo entregar.
- Secretos: `RESEND_API_KEY` y `RESEND_FROM`. Sin dominio propio verificado se usa `onboarding@resend.dev`, que solo entrega al correo de la cuenta de Resend.

![Registro de correos enviados en Resend](capturas/resend-correos.jpg)

![Vista previa en Resend del recibo de pago con la plantilla de Squadra](capturas/correo-recibo.jpg)

En las capturas de Stripe y Resend se han difuminado los correos personales.

---

## 5. Cómo se ha comprobado

| Qué | Prueba |
|---|---|
| Pantallas y flujos de la app | `flutter test` (widget tests de cada módulo) |
| Checkout, webhook y correos con proveedores simulados | `node --experimental-transform-types --test test/correo/*.test.mjs` |
| Reglas de la base de datos (cuotas, recibos, rectificaciones, convocatorias) | `test/supabase/*.sql`, que terminan en `rollback` |
| Permisos y Realtime contra Supabase real | `test/supabase/recorrido_real_test.dart` con `SQUADRA_SUPABASE=1` |
| Demo completa en local | `scripts/demo-local.ps1 -Probar` |
