# Squadra · Documentación de la aplicación

Squadra coordina la temporada de un equipo de fútbol sala: quién forma parte del equipo y con qué cargo, la agenda de partidos y entrenamientos con asistencia y convocatoria, la alineación de cada partido, los gastos que se reparten entre compañeros, las cuotas que se pagan con tarjeta, la caja del equipo y los documentos privados. Funciona en web y Android con **Flutter** y usa **Supabase** (Auth, PostgreSQL, Realtime, Storage y Edge Functions), **Stripe** para los cobros, **Resend** para los correos y **Google** para iniciar sesión.

- Web publicada: <https://squadra.lmpablos.com>
- Instalación, demo local y pruebas paso a paso: [README](../README.md)
- Enunciado y criterios de aceptación: [docs/requisitos.md](../docs/requisitos.md) · Estado del plan: [docs/plan.md](../docs/plan.md)
- Cómo se ha usado la IA en el proyecto: [Bitácora de IA](BITACORA_IA.md)

## Índice

1. [Qué es Squadra](#1-qué-es-squadra)
2. [Recorrido por la aplicación](#2-recorrido-por-la-aplicación)
3. [Usuarios, cargos y permisos](#3-usuarios-cargos-y-permisos)
4. [Arquitectura](#4-arquitectura)
5. [Modelo de datos](#5-modelo-de-datos)
6. [Seguridad en la base de datos](#6-seguridad-en-la-base-de-datos)
7. [Tiempo real](#7-tiempo-real)
8. [El dinero: reparto, saldos, cuotas y caja](#8-el-dinero-reparto-saldos-cuotas-y-caja)
9. [Documentos y fotos](#9-documentos-y-fotos)
10. [Inicio de sesión con Google](#10-inicio-de-sesión-con-google)
11. [Pagos con Stripe](#11-pagos-con-stripe)
12. [Correos con Resend](#12-correos-con-resend)
13. [Configuración y claves](#13-configuración-y-claves)
14. [Despliegue](#14-despliegue)
15. [Pruebas y calidad](#15-pruebas-y-calidad)
16. [Guion de demostración](#16-guion-de-demostración)
17. [Decisiones de diseño y limitaciones](#17-decisiones-de-diseño-y-limitaciones)

---

## 1. Qué es Squadra

El enunciado de la asignatura es «Viaje en Común»: una app para organizar un viaje en grupo con itinerario compartido, gastos repartidos y documentos. Squadra es su **variante 4, «Temporada de Club»**, con el mismo modelo llevado a un equipo de fútbol sala:

| Enunciado (viaje) | Squadra (temporada) |
|---|---|
| Viaje | Temporada (liga, copa o torneo) |
| Itinerario | Agenda: partidos, entrenamientos, reuniones y desplazamientos |
| Propietario / editor / lector | Responsable / entrenador o capitán / jugador |
| Gastos y reparto | Gastos compartidos con reparto al céntimo |
| Liquidación de saldos (ampliación) | Tesorería: cuotas, caja del equipo, cobro de saldos y reembolsos |
| Documentos del viaje | Documentos del equipo (reglamentos, reservas, recibos) |

Además de lo que pide el enunciado, Squadra añade asistencia y convocatoria por partido con lista de espera, alineación en una pista dibujada, acta del partido y voto al MVP, cartas de jugador con foto y estadísticas, cobros reales en modo prueba de Stripe, avisos por correo y push, recordatorios automáticos, agenda en el calendario del móvil y exportación de gastos a CSV.

---

## 2. Recorrido por la aplicación

Las capturas de la app están hechas el 11 de diciembre de 2026 con la demo local (`scripts/demo-local.ps1`): la temporada «Liga de invierno 2026-27» con 14 miembros, cuotas, gastos y la convocatoria de la jornada 8.

### 2.1 Landing y acceso

En el navegador, `squadra.lmpablos.com` abre siempre una **landing pública**, con o sin sesión. Explica la app con la estética de Squadra: la carta de jugador que el visitante personaliza, las secciones con sus colores y fotos propias generadas con IA. Desde ella, «Entrar» lleva a `/entrar` y «Crea tu equipo» a `/alta`. Dentro de la app, el logo de Squadra de la barra vuelve a la landing. La APK no tiene landing: abre directamente el acceso.

Quien entra sin conocer la app ve qué es antes de iniciar sesión. Se puede entrar con correo y contraseña (con confirmación por correo y recuperación de contraseña) o con Google. En móvil, la explicación es un bloque plegable encima del formulario.

![Pantalla de acceso con la explicación de la app y Continuar con Google](capturas/app-acceso.jpg)

### 2.2 Mis temporadas

Cada cuenta ve solo las temporadas de las que es miembro, cada una con su cargo. La temporada principal muestra el próximo partido; «Lo que viene» junta las próximas citas de todas las temporadas. Desde aquí se crea una temporada nueva (quien la crea queda como responsable), se une uno con un código de invitación o se consultan las archivadas.

![Mis temporadas: temporadas activas con su cargo, Nueva temporada, Unirse con código y Archivadas](capturas/app-temporadas.jpg)

### 2.3 Portada de la temporada

Cada sección tiene su color y su bloque: la Agenda con el próximo partido, la Plantilla con la alineación, los Gastos, la Tesorería con tu saldo y los Documentos. Arriba, una barra de pestañas; en móvil, una barra inferior.

![Portada de la temporada con los bloques de cada sección](capturas/app-inicio.jpg)

![La misma portada en móvil, con la barra inferior de secciones](capturas/app-movil.jpg)

### 2.4 Agenda, asistencia y convocatoria

Responsable, entrenador y capitán crean y editan actividades: fecha, hora, pabellón, dirección («Cómo llegar» abre el mapa), hora de convocatoria y equipamiento. Cada miembro responde «Voy» o «No voy» a partidos y entrenamientos. En los partidos, «Voy» convoca directamente mientras queden plazas (14); si no, el jugador pasa al final de la **lista de espera**, y una baja da la plaza al primero de la lista. El cuerpo técnico puede reordenar la lista y elegir a quién sustituye un convocado. Los cambios llegan en directo a quien tenga la agenda abierta.

![Agenda con el próximo partido y un entrenamiento con su respuesta de asistencia](capturas/app-agenda.jpg)

### 2.5 Acta del partido y MVP

Cuando un partido ya ha empezado, el cuerpo técnico rellena el **acta**: el resultado y los goles y asistencias de cada convocado. Durante 24 horas los convocados votan al **MVP** (un voto por cabeza, nunca a uno mismo, se puede cambiar mientras siga abierta). El recuento solo se ve al cerrar la votación y un empate da un MVP compartido. Con el acta guardada la convocatoria queda fija: el servidor rechaza cambios de asistencia y la app ya no enseña «Voy» y «No voy». Las estadísticas suben a la carta del jugador: partidos, goles y asistencias, carta de oro si ha sido MVP alguna vez y el distintivo «MVP» si lo fue en el último partido.

![Acta abierta vista por el responsable](capturas/ampliacion/acta-abierta-responsable-1440.png)

![Acta cerrada con el MVP, vista por un jugador en el móvil](capturas/ampliacion/acta-cerrada-jugador-390.png)

### 2.6 Plantilla y alineación

«Equipo completo» lista a los miembros con su cargo y permiso; el responsable invita con un código corto de 8 caracteres (`K7QM-2XPA`, sin letras que se confundan como 0/O o 1/I) y un QR: quien lo escanea con la cámara del móvil abre Squadra con el código ya escrito, y el correo de invitación lleva el mismo enlace en su botón. El código va atado al correo invitado, así que a otra cuenta no le sirve; se acepta con o sin guion, en minúsculas o pegando el enlace, y los códigos antiguos siguen valiendo. También cambia cargos y revoca invitaciones pendientes. En «Próximo partido», los convocados se colocan en la pista por posición (portero, cierre, alas y pívot) y el resto va al banquillo; cada partido conserva su alineación.

![Alineación del próximo partido: 3 en pista y 3 de 14 convocados](capturas/app-alineacion.jpg)

![Equipo completo con el cargo y el permiso de cada miembro](capturas/app-equipo.jpg)

### 2.7 Gastos compartidos

Cualquier miembro con permiso de edición registra quién pagó, cuánto y entre quiénes se reparte, a partes iguales o con importes propios. Se filtran por categoría (pista, inscripción, arbitraje, equipaciones, balones, transporte, otros) y por quién pagó. «Exportar CSV» descarga una fila por participante y el resumen de saldos con su estado («Pagado», «Devuelto», «Al día» o «Pendiente»). Un gasto mal registrado no se edita en silencio: se **rectifica** y queda el historial de versiones.

![Gastos compartidos con su total y sus categorías](capturas/app-gastos.jpg)

### 2.8 Tesorería

Todo el dinero va a la caja del equipo, nunca entre compañeros. Tres pestañas:

- **Cobros**: el responsable crea cuotas (inscripción, equipación, mensualidad…) desde el panel «Nuevo cobro», con un importe por persona (o uno distinto para cada uno) y una fecha límite, y ve cuánto se ha cobrado de cada una.
- **Gastos y saldos**: lo que cada uno pagó frente a lo que le corresponde, cuadrado al céntimo. «Cobrar saldos» convierte lo que cada uno debe en un cobro.
- **Caja**: ingresos (cuotas pagadas) y salidas (reembolsos a quien adelantó dinero).

![Cobros del equipo vistos por el responsable](capturas/app-cobros.jpg)

![Saldos de los gastos: quién debe recibir y quién está al día](capturas/app-saldos.jpg)

![Caja del equipo](capturas/app-caja.jpg)

El jugador ve solo lo suyo: lo que tiene que pagar, cada cuota con su fecha límite y el botón «Pagar con tarjeta». Cuando un pago está confirmado, «Recibo» descarga su recibo en PDF.

![Tesorería vista por un jugador, con sus tres cuotas pendientes](capturas/app-tesoreria.jpg)

### 2.9 Documentos

Reglamentos, reservas de pista o recibos en PDF, JPEG o PNG de hasta 10 MB. Los ven todos los miembros; los suben quienes pueden editar. Cada documento muestra quién lo subió y cuándo.

![Documentos del equipo](capturas/app-documentos.jpg)

### 2.10 Mi perfil

La carta del jugador con su posición, dorsal y estadísticas, la foto (se encuadra y se comprime en el propio dispositivo), el nombre visible y las temporadas de la cuenta con su cargo. Desde aquí también se:

- **comparte la carta** como imagen 1080 × 1350 con el menú del sistema;
- **suscribe la agenda al calendario** del móvil o de Google con un enlace `webcal://` privado, que se puede cambiar si se ha compartido por error;
- **activan los avisos push** del dispositivo: «Has entrado en la convocatoria», «Eres el 1.º en espera» y el recordatorio la víspera del partido. En la web usan Web Push y en la APK, Firebase Cloud Messaging.

![Mi perfil con la carta de jugador y las temporadas de la cuenta](capturas/app-perfil.jpg)

En «Privacidad» están los textos legales (privacidad, términos, cookies y aviso legal), servidos como páginas estáticas en `squadra.lmpablos.com/legal/`, y el botón «Eliminar mi cuenta». Para confirmarlo hay que escribir ELIMINAR. La función `eliminar-cuenta` borra el acceso, la foto, los dispositivos, los calendarios y las temporadas en las que la persona era el único miembro. En los demás equipos el perfil pasa a llamarse «Usuario eliminado», para que los saldos de los compañeros sigan cuadrando, y esa cuenta ya no se puede convocar ni recibe cuotas nuevas. Quien es responsable de una temporada con más miembros tiene que ceder antes el cargo desde el panel del equipo. Los pagos confirmados y sus recibos se conservan 6 años por obligación legal (art. 30 del Código de Comercio, art. 66 de la Ley General Tributaria): un trigger impide borrarlos por cualquier camino, y una temporada en solitario con recibos se archiva y anonimiza en lugar de borrarse. Al registrarse hay que marcar que se tienen 14 años o más y que se aceptan los textos. Las consultas de privacidad llegan a `privacidad@avisos.lmpablos.com`, que recibe Resend. Los textos son de un proyecto académico y no los ha revisado un profesional del derecho.

---

## 3. Usuarios, cargos y permisos

Una cuenta puede estar en varias temporadas con un cargo distinto en cada una. El cargo deportivo determina el permiso:

| Cargo | Permiso | Qué puede hacer |
|---|---|---|
| Responsable | Propietario | Todo: datos de la temporada, invitaciones, cargos, cuotas, caja, archivar y reactivar |
| Entrenador, capitán | Editor | Crear actividades, gastos y documentos; editar o borrar lo suyo; convocar y alinear |
| Jugador | Lector | Consultar todo, responder a su asistencia, pagar sus cuotas y confirmar sus reembolsos |

| Acción | Responsable | Entrenador / capitán | Jugador |
|---|---|---|---|
| Consultar la temporada, sus miembros y su contenido | Sí | Sí | Sí |
| Crear actividades, gastos y documentos | Sí | Sí | |
| Editar o borrar actividades, gastos y documentos | Cualquiera | Los suyos | |
| Responder «Voy» / «No voy» | Sí | Sí | Sí |
| Convocar y alinear | Sí | Sí | |
| Invitar, revocar invitaciones y cambiar cargos | Sí | | |
| Crear cuotas, cobrar saldos y registrar reembolsos | Sí | | |
| Pagar sus propias cuotas | Sí | Sí | Sí |
| Archivar o reactivar la temporada | Sí | | |

**Administrador.** Por encima de los cargos hay un administrador de la plataforma. La primera cuenta se dio de alta a mano en `privado.superadmins`; después, solo otro administrador puede dar o quitar el rol desde el panel y ve en «Mi perfil» el botón «Panel de administración», una pantalla completa con menú lateral:

- **Resumen:** cifras con su variación frente al mes anterior (usuarios, cobrado, gastos, actividades), activos en 30 días, temporadas, partidos con acta y cobrado con tarjeta; gráficas de cobros y gastos, altas de usuarios, actividades por tipo, miembros por cargo y pagos por estado; las temporadas con más miembros y las próximas actividades de toda la plataforma.
- **Temporadas:** tabla con búsqueda, filtros y orden por columna (responsable, fechas, miembros, actividades, cobrado, gastos y estado). Desde cada fila se gestiona la plantilla (cambiar cargos y quitar a quien no tenga movimientos), se editan los datos, se cambia el responsable (el anterior pasa a entrenador), se archiva o reactiva y se elimina la temporada entera con sus documentos, salvo si tiene pagos con recibo.
- **Actividades:** todas las de la plataforma, con filtros (próximas, pasadas, partidos) y borrado.
- **Usuarios:** alta, último acceso, temporadas y estado; se puede cambiar el nombre, cerrar sus sesiones, dar o quitar el rol de administrador, bloquear o desbloquear y eliminar la cuenta (igual que «Eliminar mi cuenta»: lo compartido se anonimiza y los recibos se conservan). No se puede eliminar ni bloquear la propia cuenta ni la de otro administrador, ni a un responsable con equipo sin cambiar antes el responsable.
- **Pagos:** los 1000 más recientes de toda la plataforma, con filtros por estado y exportación a CSV. Son de solo lectura, porque los que tienen recibo se conservan 6 años.
- **Registro:** cada acción del panel queda anotada con quién la hizo y cuándo (`privado.registro_admin`, sin acceso desde la API).
Los borrados piden escribir ELIMINAR; el resto de acciones, una confirmación. Los borrados con archivos los hace la Edge Function `admin`: comprueba con la sesión de quien llama que es administrador y que el borrado es posible, borra los archivos de Storage y después los datos.
- **Sistema:** estado de las tareas de pg_cron en las últimas 24 horas, avisos en cola, dispositivos, recibos por enviar y espacio por bucket.

Cada función `admin_*` comprueba en la base de datos que quien llama es administrador, que la sesión de su token sigue abierta y que la cuenta no está bloqueada ni eliminada: bloquear a un administrador o cerrar sus sesiones le quita el acceso al momento, sin esperar a que caduque el token. Un administrador no puede bloquear ni eliminar a otro sin quitarle antes el rol.

**Verificación en dos pasos.** Las funciones del panel exigen además que la sesión se haya confirmado con el código de 6 cifras de una app como Google Authenticator o Duo Mobile (nivel `aal2` del token de Supabase Auth). La primera vez que se abre el panel se muestra un QR para darla de alta; después, cada vez que se entra con contraseña, se pide el código. Con solo la contraseña robada no se puede usar el panel ni quitar la verificación. Si se pierde el móvil, se recupera borrando el factor desde el panel de Supabase (Authentication → Users). No cambia la RLS ni los permisos de las temporadas (`20261210090000_super_admin.sql`, `20261210110000_panel_admin.sql`, `20261210120000_admin_total.sql`, `20261210130000_administrador.sql`, `test/supabase/super_admin.sql`, `test/supabase/admin_total.sql`, `test/admin/panel_admin_test.dart`).

**Verificación por correo (desplegada el 10/12).** Cada cuenta elige en «Mi perfil» su segundo paso: app de verificación, código por correo o ambas; con ambas, al entrar se elige. Quien pierde el móvil recibe un código por correo que le deja entrar y quita la app; si es administrador, el panel queda cerrado 24 horas y queda anotado en el registro. El código es de 6 cifras, caduca en 15 minutos, admite 5 intentos y se pueden pedir uno por minuto y cinco al día; solo se guarda su huella. El panel exige siempre la app. En «Mi perfil», el botón «Verificación en dos pasos» abre una pantalla con los dos métodos y lo que hay que hacer si se pierde el móvil.

**Caducidad del panel (desplegada el 10/12).** El servidor cuenta 15 minutos desde la última confirmación del código. Para bloquear o desbloquear cuentas, cambiar el rol de administrador, cerrar sesiones o borrar cuentas y temporadas, el plazo es de 5 minutos. Al vencer el plazo del panel se ocultan sus datos. Si una operación requiere un código más reciente, la app lo pide y retoma la operación una vez confirmada la identidad.

El registro incluye las entradas al panel y las acciones del administrador. Guarda la sesión y, cuando Supabase Auth los conoce, su dirección IP y la familia del navegador. Las migraciones de vigencia y registro se aplican antes de actualizar la función `admin` y la app.

La app solo muestra los botones que corresponden a cada cargo, pero **quien decide es la base de datos**: una petición directa a Supabase, saltándose la app, se rechaza igual (lo comprueban las pruebas reales con una cuenta lectora y con una cuenta ajena). Una temporada archivada se puede consultar pero no modificar.

---

## 4. Arquitectura

```mermaid
flowchart LR
    App["App Flutter<br/>(web y Android)"]
    subgraph Supabase
        Auth["Auth<br/>correo + Google"]
        DB["PostgreSQL<br/>RLS + funciones"]
        RT["Realtime"]
        ST["Storage<br/>buckets privados"]
        EF["Edge Functions"]
        CR["pg_cron"]
    end
    Google["Google OAuth"]
    Stripe["Stripe Checkout<br/>(modo prueba)"]
    Resend["Resend"]
    Push["Web Push y FCM"]
    Cal["Calendario<br/>(Google, iOS…)"]

    App -- "inicio de sesión" --> Auth
    Auth <--> Google
    App -- "lecturas (RLS) y RPC" --> DB
    DB -- "revisión de la temporada" --> RT --> App
    App -- "archivos con enlace firmado" --> ST
    App -- "pagar / avisar" --> EF
    EF --> Stripe
    Stripe -- "webhook firmado" --> EF
    EF --> Resend
    CR -- "recordatorios y avisos" --> EF
    EF --> Push --> App
    Cal -- "enlace .ics privado" --> EF
```

**La regla de todo el proyecto: la app nunca decide nada que importe.** Lee lo que RLS le deja ver y escribe siempre a través de funciones de la base de datos o de Edge Functions, que comprueban permisos, importes y estados en el servidor.

### Código de la app (`lib/`)

| Carpeta | Contenido |
|---|---|
| `configuracion/` | Arranque, lectura y validación de la configuración de Supabase |
| `cuenta/` | Acceso, registro, Google, recuperación, Mi perfil y la foto de la carta |
| `temporadas/` | Mis temporadas, la ficha y la portada de cada temporada, formularios |
| `equipo/` | Plantilla, invitaciones, cargos, alineación y la animación de «¡Nuevo fichaje!» |
| `agenda/` | Actividades, asistencia, convocatoria con lista de espera, suscripción en directo y enlace al calendario |
| `partido/` | Acta del partido y voto al MVP |
| `gastos/` | Gastos compartidos, reparto en céntimos, rectificación y su servicio |
| `balance/` | Tesorería: cobros, saldos, caja, pagos con tarjeta y reembolsos |
| `documentos/` | Subida con progreso, apertura con enlace firmado y retirada |
| `plantilla/` | La carta de jugador y su foto |
| `tema/` | Colores, tipografías y componentes comunes (carpeta, mosaicos, barras) |
| `comun/` | Avisos por correo y push, fechas, identificadores, estados de lectura y la ubicación en la URL de la web |

### La web: direcciones, landing y cabeceras

Cada pantalla de la web tiene su dirección y su título de pestaña. Al recargar se vuelve a la misma pantalla, y el botón atrás del navegador cierra la pantalla abierta.

| Dirección | Pantalla |
|---|---|
| `/` | Landing (HTML estático, `web/index.html` y `web/landing/`) |
| `/entrar`, `/alta`, `/recuperar`, `/nueva-clave` | Acceso, registro, pedir el enlace y nueva contraseña |
| `/temporadas` | Mis temporadas |
| `/temporada/<id>` y `/temporada/<id>/<sección>` | Portada y secciones (`agenda`, `gastos`, `tesoreria`, `documentos`, `plantilla`) |
| `/mi-perfil` | Mi perfil |
| `/unirse/<código>` | Unirse con un código de invitación (también sin sesión: se abre al entrar) |

- `web/arranque.js` decide qué cargar. En la raíz, la landing. En cualquier otra dirección, la app Flutter (`usePathUrlStrategy`).
- Lo que llega a la raíz con datos se reenvía a la app sin perderlos: Google, confirmación de correo, recuperación de contraseña y los enlaces antiguos con almohadilla (`/#/temporada/…`, `/#/unirse/…`).
- Cada pantalla escribe su dirección con `UbicacionWeb.ir` (`lib/comun/ubicacion.dart`), sin añadir historial.
- Los correos, los avisos push y la vuelta de Stripe llevan a la pantalla de la app, nunca a la landing.
- Cloudflare Pages sirve `index.html` en cualquier dirección (modo SPA, sin `404.html` ni `_redirects`).
- `web/_headers` añade una política de seguridad de contenido (CSP) completa:
  - solo scripts propios y el motor CanvasKit de Flutter, sin código en línea;
  - conexiones solo a Supabase y a las fuentes de Flutter;
  - ninguna web puede incrustarla;
  - además, `Permissions-Policy`, `nosniff` y HSTS.
- `web/robots.txt` deja indexar la landing, el acceso y los textos legales, y aparta las pantallas privadas (`/temporadas`, `/temporada/`, `/mi-perfil`, `/unirse/`, `/nueva-clave`). `web/sitemap.xml` lista las páginas públicas.
- Las fotos de la landing van en WebP con varias anchuras (`srcset` y `sizes`): el móvil descarga la de 600 o 960 px y no la de 1440. La portada se pide con prioridad alta. En Lighthouse (11/12/2026) la landing saca 100 en accesibilidad y en buenas prácticas.

Cada módulo separa la **pantalla** (widgets), el **servicio** (las llamadas a Supabase detrás de una interfaz, que en las pruebas se sustituye por un doble) y la **lógica pura** (reparto, saldos, alineación), que se prueba sin red.

---

## 5. Modelo de datos

```mermaid
erDiagram
    direction LR
    temporadas ||--o{ miembros : tiene
    temporadas ||--o{ invitaciones : emite
    temporadas ||--o{ actividades : programa
    actividades ||--o{ asistencias : recoge
    temporadas ||--o{ gastos : registra
    gastos ||--o{ repartos : "se reparte en"
    gastos ||--o{ rectificaciones_gasto : "conserva versiones"
    temporadas ||--o{ cuotas : cobra
    cuotas ||--o{ cargos_cuota : "un cargo por persona"
    cuotas ||--o{ pagos : recibe
    temporadas ||--o{ salidas_caja : "reembolsos"
    temporadas ||--o{ fichas_documentos : guarda
    actividades ||--o| actas : "resultado"
    actividades ||--o{ estadisticas_partido : "goles y asistencias"
    actividades ||--o{ votos_mvp : "un voto por convocado"
    miembros ||--o| calendarios : "enlace .ics"
    perfiles ||--o{ miembros : "es miembro"
```

| Bloque | Tablas |
|---|---|
| Equipo | `temporadas`, `miembros` (cargo, posición, dorsal, puesto en pista), `perfiles`, `invitaciones` |
| Agenda | `actividades`, `asistencias` (respuesta, convocado, lista de espera y puesto en ese partido), `calendarios` (enlace .ics por miembro) |
| Partido | `actas`, `estadisticas_partido`, `votos_mvp` |
| Gastos | `gastos`, `repartos`, `rectificaciones_gasto` y la vista `saldos` |
| Tesorería | `cuotas`, `cargos_cuota`, `pagos`, `salidas_caja`, `transferencias` (históricas) |
| Documentos | `fichas_documentos`, la vista `documentos` y el bucket `documentos-temporada` |
| Solo servidor | `privado.preparaciones_checkout`, `privado.recibos_tarjeta`, `privado.avisos_enviados`, `privado.dispositivos_push`, `privado.cola_push`, `privado.config_push` |

Todo el esquema está en [`supabase/migrations/`](../supabase/migrations): **61 migraciones** que se aplican en orden con `supabase db push`, así que el proyecto se puede reconstruir desde cero y el historial del panel coincide con el repositorio. Los importes se guardan siempre en **céntimos enteros** (`bigint`), nunca en decimales.

![Editor de tablas de Supabase](capturas/supabase-tablas.jpg)

![Historial de migraciones aplicadas en el proyecto](capturas/supabase-migraciones.jpg)

---

## 6. Seguridad en la base de datos

- **Lectura con RLS.** Todas las tablas tienen Row Level Security. Un miembro solo ve las filas de sus temporadas; una cuenta ajena no ve nada, ni siquiera conociendo los identificadores.
- **Escritura solo por funciones.** El cliente no tiene permisos de `insert`, `update` ni `delete`. Cada acción es una función `public.*` que llama a otra `privado.*` con `security definer`, que:
  1. bloquea la temporada (`for update`) para que dos acciones a la vez no se pisen;
  2. comprueba el cargo y si la temporada está archivada;
  3. valida importes, fechas y estados;
  4. escribe todo en una sola transacción: o se guarda todo o nada.
- **Operaciones idempotentes.** Las acciones llevan un identificador generado en el cliente; repetirla (doble clic, reintento tras un corte) no duplica nada. Aceptar la misma invitación desde dos dispositivos a la vez deja una sola membresía.
- **Topes de texto.** Títulos, conceptos y nombres admiten hasta 120 caracteres, las direcciones 200 y las notas 1000. Lo comprueba la base de datos aunque se llame a la API sin pasar por la app, y los formularios cortan en el mismo punto.
- **Pruebas de intrusión (09/12).** Con una cuenta ajena y un jugador se intentaron las 29 escrituras sobre otra temporada, escrituras directas en tablas, lecturas cruzadas y ataques a Storage: todo se rechazó y la base de datos quedó idéntica. El detalle está en [`docs/plan.md`](../docs/plan.md).
- **Inyección SQL (10/12).** No hay SQL montado con texto: ni `EXECUTE` dinámico en las funciones, ni filtros construidos con cadenas en la app o en las Edge Functions; PostgREST pasa cada valor como parámetro. `scripts/ataques_inyeccion.mjs` lanza 58 ataques contra la demo local (cargas `' or 1=1--` y `DROP TABLE` en filtros, `select`, `order` y parámetros; operadores para saltarse la RLS; acceso a los esquemas `privado`, `auth` y `storage`; funciones internas como `pg_sleep` o `pg_read_file`; borrados y cambios masivos; autoascenso a responsable; tokens falsificados o sin firma). Todos se rechazan, el texto malicioso se guarda como texto y las tablas y recuentos quedan idénticos.
- **Escaneo 360 de seguridad (10/12).** Repaso desde muchos ángulos con ataques contra la demo local y consultas de solo lectura a producción: autenticación y verificación en dos pasos (con solo la contraseña no se puede añadir otra app de verificación: `insufficient_aal`), enumeración de cuentas (el inicio de sesión y la recuperación responden igual exista o no el correo), pagos (importes, cuotas y temporadas ajenas, confirmar sin Stripe: todo rechazado), recibos ajenos, firma de Stripe, vuelta de pago, tareas programadas, Storage (privado, tipos y tamaños limitados), PDF, cabeceras web, secretos (ninguno en el repositorio ni en la web publicada), Android, dependencias y correo (SPF y DKIM correctos). Se corrigieron tres fallos:
  - **Inyección en el calendario:** un `
` suelto en el título de una actividad colaba propiedades o eventos falsos (con enlaces) en el calendario suscrito de todo el equipo. Ahora se escapa cualquier salto de línea y se quitan los caracteres de control (`calendario/ics.ts`).
  - **Agotamiento del cupo de correo:** una sola cuenta podía disparar 200 correos al día a direcciones cualquiera y dejar a todos sin correos de confirmación, recuperación de contraseña y recibos. Ahora los avisos de la app tienen un tope de 30 al día por cuenta y de 60 para la plataforma (`20261210160000_limite_correos.sql`).
  - **Contraseñas:** mínimo de 8 caracteres en la app y en `supabase/config.toml`.
  En los paneles: DMARC de `lmpablos.com` pasa de `p=none` (registro compartido de IONOS) a un TXT propio con `p=quarantine`; Supabase Auth exige 8 caracteres (comprobado: rechaza 7 con `weak_password`) y el token de acceso caduca a los 15 minutos, así que una cuenta bloqueada pierde el acceso en ese plazo. La protección de contraseñas filtradas exige el plan Pro.
  - **Verificación en dos pasos para toda la app:** con la contraseña robada de una cuenta con app de verificación (sesión `aal1`) se podía usar la app como esa persona y hasta borrar su cuenta; el código solo se pedía en el panel. Ahora el servidor exige el código para todo: un *pre-request* de PostgREST (`privado.antes_de_cada_peticion`), una política restrictiva `segundo_paso` en cada tabla (lecturas y tiempo real) y en Storage, y `quienLlama` en las funciones. La app pide el código nada más entrar, también antes de cambiar la contraseña desde el enlace de recuperación (`20261210170000_verificacion_obligatoria.sql`, `lib/cuenta/pedir_codigo.dart`). Una tabla nueva sin la política hace fallar `test/supabase/verificacion_obligatoria.sql`.
  - **Para cualquier usuario:** desde «Mi perfil», un interruptor activa la verificación en dos pasos (QR para Google Authenticator, Duo Mobile u otra app) o la quita tras confirmar (`lib/cuenta/interruptor_verificacion.dart`). Desde ese momento el servidor exige el código a esa cuenta, igual que al administrador.
  - Auth ya impide sin el código quitar la app de verificación y cambiar el correo o la contraseña (`insufficient_aal`, comprobado). Una invitación adivinada no sirve: va ligada al correo del invitado.
  - Se quitó de *Redirect URLs* la dirección de red local `http://192.168.1.133:5302/` (sin HTTPS): permitía a alguien en la misma red recibir un enlace de acceso ajeno.
- **Revisión del 11/12 con los avisos de Supabase.** Los asesores de seguridad y rendimiento señalaban cuatro funciones de cálculo (`lista_convocados`, `lista_espera`, `titulares_partido`, `mvp_partido`) con el `search_path` sin fijar y tres claves ajenas sin índice (`asistencias`, `actas` y el registro del administrador). Se corrigen en `20261211090000_indices_y_search_path.sql`. Quedan solo avisos esperados: las tablas de `privado` sin políticas, porque nadie de fuera las lee, y la protección de contraseñas filtradas, que exige el plan Pro.
- **Funciones privadas.** Las del esquema `privado` no se pueden llamar desde fuera; los permisos de ejecución se revocan y se conceden explícitamente en cada migración.

![Políticas RLS en el panel de Supabase](capturas/supabase-rls.jpg)

---

## 7. Tiempo real

Las pantallas no se suscriben a cada tabla. Cuando algo cambia, la función que escribe sube un contador en la fila de la temporada (`revision_agenda`, `revision_tesoreria`). La app escucha esa fila por Realtime y vuelve a pedir los datos, que siguen pasando por RLS: nadie recibe por el canal datos que no podría leer.

Si se corta la conexión, la Agenda y la Tesorería lo avisan y recargan al volver, para que nadie vea cifras viejas como si fueran actuales. La prueba real lo comprueba con dos cuentas: la capitana cambia el pabellón y la otra sesión lo recibe sin recargar.

---

## 8. El dinero: reparto, saldos, cuotas y caja

### Reparto al céntimo

Un gasto de 10,00 € entre tres personas se guarda como **3,34 + 3,33 + 3,33**: el céntimo que sobra va al primero según el orden de selección. Un reparto personalizado tiene que sumar exactamente el total (19,99 € de un gasto de 20,00 € se rechaza sin dejar nada a medias). La regla está en la base de datos y en Dart, y una prueba compara las dos.

### Saldos

Para cada miembro: lo que pagó menos lo que le corresponde. La suma de todos los saldos es siempre cero, «cuadra al céntimo».

### Cuotas y caja

El dinero va siempre a la caja del equipo:

1. El responsable crea una cuota con un importe por persona y, si quiere, una fecha límite. A cada miembro elegido le llega un aviso por correo.
2. Cada jugador paga su parte con tarjeta (Stripe). El pago solo cuenta cuando Stripe lo confirma.
3. Lo cobrado entra en la caja.
4. «Cobrar saldos» convierte lo que cada uno debe por los gastos en un cobro.
5. Quien adelantó dinero recibe un **reembolso** desde la caja: el responsable lo registra y el beneficiario confirma que lo ha recibido. Nunca se devuelve más de lo que se le debe ni más de lo que hay en caja.

Una cuota con pagos, aunque estén cancelados, no se puede borrar, para que el historial cuadre. Una cuota vencida sin pagar genera recordatorios automáticos.

### Rectificar un gasto

Un gasto no se edita en silencio: se **rectifica**. La versión anterior queda en `rectificaciones_gasto` con quién y cuándo la cambió. Si el gasto ya se convirtió en cobros o reembolsos, la rectificación se rechaza para no descuadrar lo que ya se pagó.

---

## 9. Documentos y fotos

- **Documentos** (bucket `documentos-temporada`, privado, 10 MB, PDF/JPEG/PNG). La subida va en tres pasos: reservar la ficha, subir el archivo con progreso y confirmarla; hasta entonces no aparece en la lista. Si falla, la ficha ofrece «Reintentar» (con el mismo identificador, sin duplicar) o «Descartar». Para abrirlo se pide un **enlace firmado de 60 segundos**; una cuenta ajena no puede firmarlo aunque conozca la ruta.
- **Fotos de perfil** (bucket `fotos-perfil`, 96 KB, solo JPEG). Se encuadran y se reducen en el propio dispositivo a 384 × 384 px antes de subirlas, y solo las ven quienes comparten temporada.

![Buckets privados de Storage con sus límites](capturas/supabase-storage.jpg)

---

## 10. Inicio de sesión con Google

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

1. **Google Cloud:** un cliente OAuth «Aplicación web» cuya URI de redirección es la de Supabase (`https://<proyecto>.supabase.co/auth/v1/callback`).
2. **Supabase:** el proveedor Google activado con ese cliente y, en URL Configuration, las direcciones a las que puede volver: la web publicada, `localhost` para desarrollo y `squadra://auth/callback` para Android.
3. **App:** `lib/cuenta/servicio_cuenta.dart` llama a `signInWithOAuth`. En web vuelve a la misma página; en Android, el `intent-filter` del manifiesto recoge `squadra://auth/callback`.
4. **Perfil:** el perfil se crea con el nombre que trae Google, para que la carta no salga vacía.

![Cliente OAuth en Google Cloud](capturas/google-cliente-oauth.jpg)

![Proveedor Google activado en Supabase](capturas/supabase-google.jpg)

![Redirecciones permitidas en Supabase](capturas/supabase-redirecciones.jpg)

---

## 11. Pagos con Stripe

Stripe funciona en **modo prueba** (sandbox): se paga con las tarjetas de prueba de Stripe y no se mueve dinero real.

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

- **La app no crea cobros ni marca pagos:** solo pide una sesión de Checkout. El pago se confirma únicamente con el evento firmado de Stripe.
- **Importe comprobado en el servidor:** si la cuota cambió desde que el jugador la vio, se rechaza.
- **Sin cobros dobles:** clave de idempotencia por pago; un evento repetido no vuelve a sumar a la caja ni a enviar el recibo.
- **Caducidad:** si la sesión caduca, el webhook libera la reserva y se puede volver a pagar.
- El endpoint `…/functions/v1/stripe-webhook` escucha `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` y `checkout.session.expired`.

![Página de pago de Stripe Checkout en modo prueba](capturas/stripe-checkout.jpg)

![Endpoint del webhook en Stripe con sus cuatro eventos](capturas/stripe-webhook.jpg)

![Pagos de prueba completados en Stripe](capturas/stripe-pagos.jpg)

![Edge Functions desplegadas en Supabase](capturas/supabase-funciones.jpg)

---

## 12. Correos con Resend

| Correo | Lo envía | Cuándo |
|---|---|---|
| Invitación | `avisos` | El responsable invita a alguien |
| Cuota nueva | `avisos` | Se crea una cuota (no se avisa a quien la crea) |
| Recordatorio | `recordatorios` (pg_cron, cada 15 min de 08:00 a 22:45 UTC) | Una cuota vencida sigue sin pagar |
| Recibo, con el recibo en PDF adjunto | `stripe-webhook` | Stripe confirma un pago |
| Confirmación de alta y recuperación de contraseña | Supabase Auth, por el SMTP de Resend | Alguien se registra con correo o pide una contraseña nueva |

- La base de datos decide a quién va cada correo y qué dice; la app solo pide «avisa de esta invitación».
- Todos usan la misma plantilla y salen de `avisos.lmpablos.com`, un dominio verificado con SPF, DKIM y DMARC. Los de la app salen de `recibos@` y los de Auth, de `no-responder@` (plantillas en `supabase/templates/`).
- Las consultas de privacidad llegan a `privacidad@avisos.lmpablos.com` y se leen en Resend.
- No se envía nada a dominios reservados de las cuentas de prueba (`.test`, `.example`, `.invalid`, `.localhost`): rebotarían y restarían reputación al dominio.
- Cada envío lleva una `Idempotency-Key`: un reintento no duplica el correo. Si Resend falla, el envío queda pendiente y el cron lo reintenta; la app avisa al responsable si una invitación no se pudo entregar.

![Registro de envíos en Resend](capturas/resend-correos.jpg)

![Recibo de pago con la plantilla de Squadra](capturas/correo-recibo.jpg)

![Trabajo de pg_cron de los recordatorios](capturas/supabase-cron.jpg)

En las capturas de Stripe, Resend y Google se han ocultado los correos personales y los secretos.

### Recibos en PDF

Cada pago confirmado a la caja tiene un recibo en PDF: número (`R-AAAAMMDD-` y el principio del identificador del pago), fecha, quién pagó, concepto, equipo, temporada, forma de pago e importe. Lo genera el servidor (`_compartido/recibo_pdf.ts`, un PDF de una página escrito sin dependencias) con los datos de `datos_recibo`, que solo los devuelve a quien pagó y al propio servidor. Va adjunto al correo «Pago confirmado» y se descarga en Tesorería con «Recibo» (función `recibo`). Es un justificante, no una factura: el equipo no tiene datos fiscales y los pagos son de prueba.

### Avisos push

La función `push` envía los avisos que deja en `privado.cola_push` la base de datos: entrar en la convocatoria (también por promoción desde la lista de espera), pasar a ser el primero en espera y el recordatorio de la víspera del partido. Nadie recibe aviso por algo que ha hecho él mismo. Los navegadores reciben Web Push cifrado y firmado con VAPID; la APK, Firebase Cloud Messaging con la cuenta de servicio guardada como secreto. Un dispositivo que responde 404 o 410 se borra; un 5xx se reintenta con espera creciente.

### Agenda en el calendario

La función `calendario` no pide sesión: con el token privado del miembro devuelve la agenda de la temporada en iCalendar (zona de Madrid, líneas de 75 octetos). Un token inventado o anulado devuelve 404. El token cambia con «Cambiar enlace» y se anula al salir de la temporada.

---

## 13. Configuración y claves

Las claves se reparten en dos archivos `.env`, los dos **fuera de Git**, cada uno con su plantilla `.env.example` en el repositorio:

| Archivo | Qué guarda | Cómo se usa |
|---|---|---|
| `configuracion/.env` | URL y clave **publicable** de Supabase | `--dart-define-from-file=configuracion/.env` al compilar |
| `supabase/functions/.env` | `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `RESEND_API_KEY`, `RESEND_FROM` | `supabase secrets set --env-file supabase/functions/.env` |
| `configuracion/cuentas_prueba.json` | Contraseña de las cuentas de prueba | Pruebas contra Supabase |
| `android/key.properties` y `*.jks` | Firma de publicación de Android | `flutter build apk --release` |

Las claves secretas nunca llegan a la app. El secreto del cron vive en Vault, dentro de la base de datos. Supabase no permite volver a leer un secreto, solo su huella SHA-256: comparándola con la del `.env` local se comprueba que coinciden sin tocar producción.

![Secretos de las Edge Functions: solo nombre y huella](capturas/supabase-secretos.jpg)

---

## 14. Despliegue

| Pieza | Dónde | Cómo |
|---|---|---|
| Base de datos, Auth, Storage, Realtime | Supabase alojado | `supabase db push` aplica las migraciones pendientes |
| Edge Functions | Supabase | `supabase functions deploy <nombre> --no-verify-jwt` (cada función comprueba su propia autorización) |
| Web | Cloudflare Pages, dominio `squadra.lmpablos.com` | `flutter build web --dart-define-from-file=configuracion/.env` y `wrangler pages deploy build/web --project-name squadra-club`. Modo SPA: no añadir `404.html` ni `_redirects`, porque Pages redirigiría `/entrar` a la raíz. Las cabeceras de seguridad van en `web/_headers` |
| Android | APK firmado | `flutter build apk --release`, con el identificador `com.lmpablos.squadra` y la firma de `key.properties` |

Los pasos completos, incluida la preparación de un proyecto Supabase nuevo y la conciliación de recordatorios o recibos dudosos, están en el [README](../README.md).

---

## 15. Pruebas y calidad

| Tipo | Qué cubre | Cómo se lanza |
|---|---|---|
| Análisis estático | Sin avisos | `flutter analyze` |
| Widget y unidad (154) | Cada pantalla y flujo con un doble del servicio; reparto, saldos, alineación, avisos | `flutter test` |
| Correo y pagos (7) | Checkout, webhook, eventos repetidos, recibos y direcciones de prueba descartadas, con proveedores simulados | `node --experimental-transform-types --test test/correo/*.test.mjs` |
| SQL (21 archivos) | Verificación en dos pasos obligatoria, verificación por correo, vigencia del código del administrador, registro de accesos y borrados, códigos de invitación, tope de correos, conservación de recibos, cuotas, recibos y su PDF, rectificaciones, convocatoria y lista de espera, acta y MVP, calendario, avisos push, límites, topes de texto, borrado de cuenta y la demo; terminan en `rollback` | `test/supabase/*.sql` |
| Deno (6 archivos, 15 pruebas) | Segundo paso en las funciones, calendario .ics, cifrado Web Push y firma VAPID, JWT de FCM, recibo en PDF, plantilla del correo | `deno test` en `supabase/functions/` |
| Carga y concurrencia | k6 contra la pila local: hasta 1.000 usuarios y carreras por la misma plaza o el mismo pago ([auditoría](../docs/audit-360/AUDIT_360.md)) | `tests/performance/correr.sh` |
| Recorridos reales (2) | Contra Supabase: permisos entre cuentas, Realtime, pagos, documentos y rechazo a una cuenta ajena | `SQUADRA_SUPABASE=1 flutter test test/supabase` |
| Interfaz en Chrome (2) | Agenda en dos sesiones a la vez y foto de perfil | `flutter drive` con ChromeDriver |

Todo se puede ejecutar de una vez contra un Supabase local en Docker:

```powershell
./scripts/demo-local.ps1 -Probar                          # datos de demo, SQL y recorridos reales
./scripts/demo-local.ps1 -Chrome -ChromeDriver RUTA       # además, las pruebas en Chrome
```

El script crea un Supabase independiente, aplica las 61 migraciones, carga tres temporadas de demo, comprueba el acceso de siete cuentas, calienta Realtime y lanza las pruebas. El 30/11/2026 pasó completo partiendo de cero, y el README se siguió desde un clon limpio del repositorio con todo en verde. En la revisión del 11/12/2026 se repitió todo: análisis sin avisos, 154 pruebas de widget en verde, 15 de Deno, las de SQL y los dos recorridos reales. Desde ese día la demo usa los puertos 44320-44322 (Windows puede reservarse el rango 49152-65535 al reiniciar) y sus fechas son relativas a hoy, así que siempre tiene un partido jugado y otro por jugar.

---

## 16. Guion de demostración

Con dos sesiones abiertas a la vez (dos perfiles de navegador):

1. Lucía crea una temporada e invita a Ana como capitana; Ana acepta el código en la segunda sesión y ve la animación de «¡Nuevo fichaje!».
2. Un jugador deja abierta la Agenda; la capitana crea un entrenamiento y cambia el pabellón. El jugador ve el cambio sin recargar.
3. Se registra un gasto de 10,00 € entre tres personas (3,34 / 3,33 / 3,33) y se consultan los saldos, que cuadran a cero.
4. El responsable crea una cuota; un jugador la paga en Stripe con una tarjeta de prueba, el pago entra en la caja y llega el recibo.
5. Un miembro abre un documento; Nora, ajena a la temporada, no la ve ni puede descargar sus archivos.
6. Opcional, la ampliación: con la convocatoria llena, un jugador marca «Voy» y entra en la lista de espera; cuando un convocado se da de baja, ocupa su plaza y le llega el aviso. Tras el partido, el capitán rellena el acta, los convocados votan al MVP y la carta del ganador pasa a oro.
7. Se archiva la temporada: la agenda y el balance siguen consultables, pero ya no se pueden modificar.

---

## 17. Decisiones de diseño y limitaciones

**Decisiones:**

- **Todo al equipo.** En lugar de pagos cruzados entre compañeros, el dinero pasa siempre por la caja; así cada uno hace un solo pago y Stripe tiene un único destinatario.
- **El servidor manda.** Permisos, importes, estados y reparto se deciden en PostgreSQL; la app muestra solo lo que el cargo permite, pero no es la barrera.
- **Céntimos enteros** en toda la cadena, de la base de datos a Stripe.
- **Rectificar en vez de editar** el dinero, para conservar el historial.
- **Landing aparte de la app.** La raíz de la web es una página estática ligera, sin capturas de la app, que no carga Flutter hasta que se entra. Cada pantalla de la app tiene su dirección limpia.
- **Estética propia**, la carpeta del entrenador, cartas de jugador y mosaicos de colores por sección, con tipografías Anton, Barlow, Teko y Kalam.

**Limitaciones conocidas:**

- Stripe en **modo prueba**: no se cobra dinero real.
- En web, la barra de progreso de una subida salta al final, porque el navegador envía el archivo de una vez; en Android avanza por trozos.
- Una subida que se abandona a medias deja una reserva invisible que no se limpia sola.
- Todo funciona en los planes gratuitos: Resend envía hasta 100 correos al día entre la app y Auth, y la capacidad de Supabase está estimada, no medida en el proyecto alojado ([auditoría](../docs/audit-360/SCALABILITY.md)).
- La APK se reparte a mano; Squadra no se publica en Google Play.
- La dirección de una temporada lleva su identificador interno (`/temporada/<uuid>`), porque las temporadas no tienen un nombre corto único.
