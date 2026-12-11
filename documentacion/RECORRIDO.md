# Recorrido de uso de Squadra

Este documento enseña la aplicación tal como la usaría un equipo, de principio a fin y pantalla a pantalla: desde la web pública hasta el panel de administración. Al final hay una captura de las tablas de la base de datos en Supabase.

Las capturas se hicieron el 11 de diciembre de 2026 sobre la demo local, con la versión de ese día y los datos de muestra de la «Liga de invierno 2026-27». Aparecen cuatro personas: **Lucía**, responsable del equipo; **Marcos**, un jugador al que se invita; **Ana**, la capitana; y **Nora**, una cuenta que todavía no es del equipo. Las pantallas de Stripe y el correo del recibo son del entorno de prueba real.

La documentación técnica completa está en [DOCUMENTACION.md](DOCUMENTACION.md).

## Índice

1. [La web pública](#1-la-web-pública)
2. [Entrar, crear una cuenta o recuperarla](#2-entrar-crear-una-cuenta-o-recuperarla)
3. [Verificación en dos pasos](#3-verificación-en-dos-pasos)
4. [Mis temporadas](#4-mis-temporadas)
5. [Crear y editar una temporada](#5-crear-y-editar-una-temporada)
6. [Invitar al equipo](#6-invitar-al-equipo)
7. [Unirse con el código](#7-unirse-con-el-código)
8. [Portada de la temporada](#8-portada-de-la-temporada)
9. [Agenda: actividades y calendario](#9-agenda-actividades-y-calendario)
10. [Confirmar asistencia](#10-confirmar-asistencia)
11. [Convocatoria y lista de espera](#11-convocatoria-y-lista-de-espera)
12. [Plantilla y alineación](#12-plantilla-y-alineación)
13. [Acta del partido y MVP](#13-acta-del-partido-y-mvp)
14. [Gastos compartidos](#14-gastos-compartidos)
15. [Tesorería: cobros](#15-tesorería-cobros)
16. [Pagar con tarjeta y recibo](#16-pagar-con-tarjeta-y-recibo)
17. [Saldos, reembolsos y caja](#17-saldos-reembolsos-y-caja)
18. [Documentos](#18-documentos)
19. [Mi perfil](#19-mi-perfil)
20. [Archivar la temporada](#20-archivar-la-temporada)
21. [Panel de administración](#21-panel-de-administración)
22. [En el móvil](#22-en-el-móvil)
23. [Una cuenta sin temporadas](#23-una-cuenta-sin-temporadas)
24. [La base de datos en Supabase](#24-la-base-de-datos-en-supabase)

---

## 1. La web pública

Al abrir `squadra.lmpablos.com` se ve la landing, que explica qué es Squadra antes de pedir una cuenta. «Entrar» lleva al acceso (`/entrar`) y «Crea tu equipo» a la ficha de inscripción (`/alta`). En la app de Android se empieza directamente en el acceso.

![Landing de Squadra en el navegador](capturas/recorrido/00-landing.jpg)

«Todo tu equipo» resume las cuatro áreas de la app con el color de cada sección.

![Funciones de Squadra por secciones](capturas/recorrido/landing-funciones.jpg)

«Una temporada con Squadra» cuenta, mes a mes, cómo se usa la app de agosto a junio.

![La temporada contada mes a mes](capturas/recorrido/landing-temporada.jpg)

En «Así se vive en la pista» el visitante se hace su carta: escribe su nombre, su dorsal y su posición, y la carta cambia al momento.

![Carta de jugador personalizable en la landing](capturas/recorrido/landing-carta.jpg)

Debajo están «¿Qué es Squadra?» y las preguntas frecuentes, que se despliegan al pulsarlas.

![Qué es Squadra](capturas/recorrido/landing-que-es.jpg)

![Preguntas frecuentes y llamada final](capturas/recorrido/landing-preguntas.jpg)

El pie enlaza los textos legales: privacidad, términos de uso, cookies y aviso legal. Son páginas estáticas en `/legal/`.

![Política de privacidad](capturas/recorrido/legal.jpg)

## 2. Entrar, crear una cuenta o recuperarla

En el acceso se entra con correo y contraseña o con Google. El logo de arriba vuelve a la landing.

![Pantalla de acceso](capturas/recorrido/01-acceso.jpg)

Quien no tiene cuenta pulsa «Crear una cuenta» y rellena la ficha de inscripción: nombre visible, correo y contraseña. La carta de jugador de arriba se rellena con el nombre mientras se escribe. Hay que marcar que se tienen 14 años o más y aceptar los textos legales; después llega un correo para confirmar la cuenta.

![Ficha de inscripción para crear una cuenta](capturas/recorrido/02-crear-cuenta.jpg)

«¿Olvidaste tu contraseña?» lleva a `/recuperar`. Squadra envía un enlace por correo y, al abrirlo, se elige una contraseña nueva. La respuesta es la misma exista o no la cuenta, para no revelar qué correos están registrados.

![Recuperar el acceso](capturas/recorrido/recuperar.jpg)

## 3. Verificación en dos pasos

Cualquier cuenta puede pedir un segundo paso al entrar. En «Mi perfil», «Verificación en dos pasos» deja elegir entre una app de verificación del móvil y un código por correo.

![Opciones de la verificación en dos pasos](capturas/recorrido/verificacion.jpg)

Con la app, Squadra enseña un QR para Google Authenticator, Duo Mobile u otra app, y la clave para escribirla a mano. Se activa al escribir el primer código de 6 cifras.

![Alta de la app de verificación con su QR](capturas/recorrido/alta-2pasos.jpg)

Desde entonces, tras la contraseña se pide el código. El servidor lo exige para cualquier dato: con solo la contraseña no se ve nada. «¿Has perdido el móvil?» envía un código por correo.

![El código de verificación al entrar](capturas/recorrido/pedir-codigo.jpg)

## 4. Mis temporadas

Lucía entra con su cuenta. La primera pantalla reúne sus temporadas. La que tiene la cita más cercana va en grande, con el próximo partido, su cargo, los miembros, lo gastado y su saldo. Debajo, «Lo que viene» lista las próximas actividades de todas sus temporadas. A los lados están los accesos para crear una temporada, unirse con un código y ver las archivadas.

![Mis temporadas](capturas/recorrido/03-mis-temporadas.jpg)

## 5. Crear y editar una temporada

En «Nueva temporada» Lucía crea la «Copa de primavera 2027». Rellena el nombre, el equipo, la sede y las fechas de inicio y fin, y añade una descripción. A la izquierda se ve cómo quedará el bloque en Mis temporadas. Quien crea la temporada pasa a ser su responsable.

![Formulario de nueva temporada](capturas/recorrido/04-nueva-temporada.jpg)

Al crearla se abre su portada, todavía vacía: sin actividades, sin gastos y con una sola integrante.

![Temporada recién creada](capturas/recorrido/05-temporada-creada.jpg)

Al pie de la portada, la responsable puede editar los datos de la temporada, subir el escudo del equipo o archivarla.

![Editar los datos de la temporada](capturas/recorrido/temporada-editar.jpg)

## 6. Invitar al equipo

En Plantilla, «Invitar al equipo» pide el correo de la persona y el cargo que tendrá: jugador, capitán o entrenador. El cargo fija lo que puede hacer en la temporada.

![Invitar al equipo](capturas/recorrido/06-invitar.jpg)

La invitación genera un código corto de un solo uso que caduca a los siete días, con su QR para escanearlo con la cámara del móvil. Squadra intenta enviarlo por correo, y el código y el enlace también se pueden copiar y compartir a mano. La pestaña «Invitaciones» lista las pendientes y permite revocarlas.

![Invitación creada con su código](capturas/recorrido/07-invitacion-creada.jpg)

## 7. Unirse con el código

Marcos entra con su cuenta, pulsa «Unirse con código» en Mis temporadas y pega el código. La invitación solo vale para la cuenta del correo invitado.

![Unirse con el código de invitación](capturas/recorrido/08-unirse.jpg)

Si abre el enlace o escanea el QR sin haber entrado, llega al acceso con el aviso «¿Te han invitado?». El código se guarda y se aplica nada más entrar o crear la cuenta.

![El enlace de invitación sin sesión iniciada](capturas/recorrido/unirse-enlace.jpg)

Al aceptar ve su carta de «¡Nuevo fichaje!» y entra en el vestuario de la temporada.

![Nuevo fichaje](capturas/recorrido/09-nuevo-fichaje.jpg)

## 8. Portada de la temporada

Lucía vuelve a la «Liga de invierno 2026-27», que ya tiene datos. La portada resume cada sección en un bloque:

- **Plantilla**, con la alineación del último partido.
- **Agenda**, con el próximo partido y la cuenta atrás.
- **Gastos compartidos.**
- **Tesorería**, con el saldo de Lucía y cuántos miembros están al día.
- **Documentos.**

![Portada de la temporada](capturas/recorrido/10-inicio-temporada.jpg)

## 9. Agenda: actividades y calendario

La Agenda enseña el próximo partido y, debajo, las actividades día a día. Se pueden filtrar por día y por categoría.

![Agenda de la temporada](capturas/recorrido/11-agenda.jpg)

Lucía crea un entrenamiento táctico para el miércoles. Indica la categoría, el título, la fecha, las horas, el pabellón, la dirección y el equipamiento.

![Formulario de nueva actividad](capturas/recorrido/12-nueva-actividad.jpg)

La actividad queda guardada. Al filtrar por su día se ve con todos sus datos, el enlace «Cómo llegar» y los botones «Voy» y «No voy».

![Actividad creada](capturas/recorrido/13-actividad-creada.jpg)

El menú de cada actividad permite editarla o eliminarla. Lo tienen la responsable, el entrenador y el capitán.

![Menú de acciones de una actividad](capturas/recorrido/actividad-acciones.jpg)

![Editar una actividad](capturas/recorrido/actividad-editar.jpg)

«Añadir a mi calendario» da un enlace privado para suscribir la agenda en el calendario del móvil o en Google Calendar. Los cambios llegan solos, y el enlace se puede cambiar si se ha compartido por error.

![Suscribir la agenda al calendario](capturas/recorrido/calendario.jpg)

## 10. Confirmar asistencia

Marcos abre el partido del lunes contra CD Las Acacias y pulsa «Voy». Su respuesta queda marcada y, como hay plazas, entra directamente en la convocatoria.

![El jugador confirma que va](capturas/recorrido/14-asistencia-jugador.jpg)

Lucía tenía la Agenda abierta en otra sesión. Sin recargar, el contador del partido pasa a «Asisten: 1». La Agenda se sincroniza en tiempo real con Supabase Realtime.

![La agenda de la responsable se actualiza sola](capturas/recorrido/15-agenda-en-directo.jpg)

## 11. Convocatoria y lista de espera

Ana y Lucía también confirman. El menú «Convocatoria» del partido enseña a los convocados (3 de 14) y desde él la responsable puede sacar a alguien o volver a convocarlo. A quien no ha respondido no se le puede convocar.

![Convocatoria del partido](capturas/recorrido/16-convocatoria.jpg)

La convocatoria admite 14 personas. Cuando está llena, quien marca «Voy» entra en la lista de espera: Nora, ya en el equipo, ve «Lista de espera · puesto 1». Si un convocado se da de baja, la primera de la lista ocupa su plaza y recibe un aviso.

![Una jugadora en la lista de espera](capturas/recorrido/lista-espera-jugador.jpg)

La responsable ve el partido con «Convocatoria (14/14) · 1 en espera». Desde el menú de cada persona puede reordenar la lista o elegir a quién sustituye un convocado.

![Convocatoria llena con su lista de espera](capturas/recorrido/lista-espera-convocatoria.jpg)

## 12. Plantilla y alineación

En Plantilla, la pestaña «Próximo partido» enseña la pista. «Completar alineación» coloca a los convocados en su posición: Ana de pívot, Marcos de ala y Lucía de portera. Arriba se ve el recuento: 3 de 5 en pista y 3 de 14 convocados.

![Alineación del próximo partido](capturas/recorrido/17-alineacion.jpg)

Al pulsar una carta se abren sus opciones: cambiarla por un suplente, mandarla al banquillo o editar la ficha.

![Opciones de un jugador en la pista](capturas/recorrido/jugador-opciones.jpg)

En la ficha se cambian la posición y el dorsal, del 1 al 99.

![Editar la posición y el dorsal](capturas/recorrido/jugador-editar.jpg)

La pestaña «Equipo completo» lista a todos los miembros con su cargo y su permiso. Desde aquí la responsable cambia cargos y edita las cartas.

![Equipo completo](capturas/recorrido/18-equipo-completo.jpg)

## 13. Acta del partido y MVP

Cuando el partido ya ha empezado, el cuerpo técnico rellena el acta: el resultado y los goles y asistencias de cada convocado.

![Formulario del acta del partido](capturas/ampliacion/formulario-acta-1440.png)

El partido enseña el resultado y los goleadores, y se abre la votación del MVP durante 24 horas. Con el acta guardada, la convocatoria queda fija y desaparecen «Voy» y «No voy».

![Acta guardada con la votación abierta](capturas/ampliacion/acta-abierta-responsable-1440.png)

Cada convocado vota en secreto a un compañero, nunca a sí mismo, y puede cambiar el voto mientras siga abierta.

![Votación del MVP en el móvil](capturas/ampliacion/voto-mvp-390.png)

Al cerrarse, se ve el MVP. Un empate da un MVP compartido.

![Acta cerrada con el MVP](capturas/ampliacion/acta-cerrada-jugador-390.png)

Las estadísticas suben a la carta: partidos, goles y asistencias. Quien ha sido MVP alguna vez tiene carta de oro, como la de Dani en la pista de la portada.

![Cartas de jugador en la portada, con la de oro del MVP](capturas/ampliacion/cartas-inicio-1440.png)

## 14. Gastos compartidos

La sección Gastos suma lo que el equipo ha pagado de su bolsillo.

![Gastos compartidos, todavía vacíos](capturas/recorrido/19-gastos.jpg)

Lucía registra 10 € en petos nuevos. Indica quién pagó y la categoría, y lo reparte a partes iguales entre Lucía, Ana y Marcos. La app calcula cada parte al céntimo: 3,34 € + 3,33 € + 3,33 €. El reparto también puede ser personalizado.

![Formulario de nuevo gasto con su reparto](capturas/recorrido/20-nuevo-gasto.jpg)

El gasto aparece en la lista y el total sube a 10,00 €.

![Gasto guardado](capturas/recorrido/21-gasto-guardado.jpg)

Al pulsar un gasto se ve su reparto.

![Detalle de un gasto con su reparto](capturas/recorrido/gasto-detalle.jpg)

Un gasto mal registrado no se edita en silencio: se rectifica, y la versión anterior queda en el historial.

![Rectificar un gasto](capturas/recorrido/gasto-rectificar.jpg)

«Exportar CSV» descarga un archivo que se abre en Excel. Tiene una fila por participante de cada gasto y, al final, el resumen de saldos con el estado de cada miembro: «Pagado», «Devuelto», «Al día» o «Pendiente».

![Exportar los gastos a CSV](capturas/recorrido/22-exportar-csv.jpg)

## 15. Tesorería: cobros

Todo el dinero pasa por la caja del equipo, nunca entre compañeros. Tesorería tiene tres pestañas. En **Cobros**, la responsable ve las cuotas del equipo y cuánto se ha cobrado de cada una.

![Cobros de la temporada](capturas/recorrido/23-tesoreria-cobros.jpg)

«Nuevo cobro» abre un panel, con el mismo estilo que el resto de formularios, para crear una cuota con el concepto, el importe por persona (o uno distinto para cada uno), la fecha límite y a quién se cobra. Con 15 € de arbitraje a trece personas, la app avisa de que se cobrarán 195 € en total.

![Formulario de nuevo cobro](capturas/recorrido/24-nuevo-cobro.jpg)

Al desplegar una cuota se ve quién ha pagado, cuándo y cómo. El lápiz cambia el importe de una persona, y al final de la lista está el botón para eliminar la cuota.

![Detalle de la cuota de diciembre con sus pagos](capturas/recorrido/cuota-detalle.jpg)

## 16. Pagar con tarjeta y recibo

Marcos ve su propia tesorería: tiene que pagar 57 € y cada cuota pendiente tiene su botón «Pagar con tarjeta».

![Tesorería vista por un jugador](capturas/recorrido/27-tesoreria-jugador.jpg)

El botón abre Stripe Checkout en modo de prueba, con el importe de la cuota. La tarjeta nunca pasa por Squadra.

![Pago de una cuota en Stripe Checkout](capturas/stripe-checkout.jpg)

Stripe avisa a Squadra con un webhook firmado y el pago queda confirmado en la caja. Al momento llega el correo de pago confirmado, enviado con Resend.

![Correo de pago confirmado](capturas/correo-recibo.jpg)

De vuelta en Squadra, a Marcos le quedan 42 €, y la cuota pagada muestra «Pagado» y el botón «Recibo».

![La cuota pagada con su recibo](capturas/recorrido/tesoreria-recibo.jpg)

«Recibo» descarga el justificante en PDF, con su número, la fecha, el concepto y el importe.

![Recibo del pago en PDF](capturas/recorrido/recibo-pdf.jpg)

## 17. Saldos, reembolsos y caja

**Gastos y saldos** enseña el saldo de cada miembro. Lucía adelantó los 10 € de los petos, así que tiene 6,66 € a su favor.

![Gastos y saldos](capturas/recorrido/25-gastos-y-saldos.jpg)

«Cobrar saldos» convierte lo que debe cada uno en un cobro del equipo, que se paga como cualquier cuota.

![Convertir los saldos en un cobro](capturas/recorrido/cobrar-saldos.jpg)

Con dinero en la caja, la responsable devuelve a quien adelantó un gasto. «Registrar reembolso» apunta la salida, y la persona la confirma desde su tesorería.

![Registrar un reembolso](capturas/recorrido/reembolso.jpg)

**Caja** resume el dinero del equipo: lo que hay en caja, lo cobrado, lo gastado y lo que queda por cobrar, con cada movimiento.

![Caja del equipo con sus movimientos](capturas/recorrido/caja-movimientos.jpg)

## 18. Documentos

En Documentos el equipo guarda archivos PDF, JPEG o PNG de hasta 10 MB. Se almacenan en Supabase Storage y solo los miembros de la temporada pueden verlos.

![Documentos del equipo, todavía vacíos](capturas/recorrido/28-documentos.jpg)

Lucía sube un PDF y le pone título y categoría.

![Datos del documento antes de subirlo](capturas/recorrido/29-subir-documento.jpg)

El documento queda guardado en la carpeta del equipo.

![Documento subido](capturas/recorrido/30-documento-subido.jpg)

## 19. Mi perfil

En «Mi perfil» cada persona elige la foto de su carta, la encuadra y cambia su nombre visible. También ve todas sus temporadas con su cargo, activa la verificación en dos pasos, lee los textos legales y cierra sesión.

![Mi perfil](capturas/recorrido/31-perfil.jpg)

«Compartir mi carta» genera una imagen de la carta con sus estadísticas para mandarla por el menú del sistema.

![Compartir la carta como imagen](capturas/recorrido/compartir-carta.jpg)

«Eliminar mi cuenta» explica qué se borra y qué se conserva, y pide escribir ELIMINAR. En los equipos, la persona pasa a «Usuario eliminado» para que los saldos de los compañeros sigan cuadrando. Los pagos con recibo se guardan 6 años por ley.

![Eliminar la cuenta](capturas/recorrido/eliminar-cuenta.jpg)

## 20. Archivar la temporada

Al acabar la temporada, la responsable la archiva desde la portada. El equipo conserva el acceso de lectura y se puede reactivar cuando se quiera.

![Archivar la temporada](capturas/recorrido/temporada-archivar.jpg)

Las archivadas se consultan desde «Archivadas», en Mis temporadas.

![Temporadas archivadas](capturas/recorrido/archivadas.jpg)

## 21. Panel de administración

La cuenta de administración de la plataforma ve en «Mi perfil» el «Panel de administración». Para entrar hace falta la verificación en dos pasos, y la sesión del panel caduca sola. El **Resumen** reúne las cifras de la plataforma con sus gráficas.

![Resumen del panel de administración](capturas/recorrido/admin-resumen.jpg)

**Temporadas** lista todas las temporadas con su responsable, sus miembros, lo cobrado y su estado. Desde aquí se archivan o se cambia el responsable.

![Temporadas en el panel de administración](capturas/recorrido/admin-temporadas.jpg)

**Usuarios** permite bloquear una cuenta, cerrar sus sesiones o eliminarla.

![Usuarios en el panel de administración](capturas/recorrido/admin-usuarios.jpg)

**Pagos** es de solo lectura y se exporta a CSV.

![Pagos en el panel de administración](capturas/recorrido/admin-pagos.jpg)

**Registro** anota cada acción del panel con quién la hizo y cuándo. No se puede editar desde la app.

![Registro de acciones del panel](capturas/recorrido/admin-registro.jpg)

## 22. En el móvil

La misma app se adapta a la pantalla del móvil. Mis temporadas se apilan en una columna.

![Mis temporadas en el móvil](capturas/recorrido/32-movil-temporadas.jpg)

Dentro de una temporada, las secciones pasan a una barra inferior.

![Portada de la temporada en el móvil](capturas/recorrido/33-movil-inicio.jpg)

## 23. Una cuenta sin temporadas

Una cuenta que no es miembro de ninguna temporada no ve los datos de ningún equipo. Solo puede crear una temporada o unirse con un código. La seguridad a nivel de fila (RLS) de Supabase garantiza que nadie lea una temporada de la que no forma parte.

![Una cuenta ajena no ve las temporadas de otros](capturas/recorrido/34-cuenta-ajena.jpg)

## 24. La base de datos en Supabase

Estas son las tablas del esquema `public` en Supabase Studio, con el número de columnas y filas.

![Tablas de la base de datos en Supabase](capturas/recorrido/35-supabase-tablas.jpg)

| Tabla | Qué guarda |
| --- | --- |
| `temporadas` | Cada liga o torneo: nombre, equipo, sede, fechas y escudo. |
| `perfiles` | El nombre visible y la foto de cada usuario. |
| `miembros` | Quién pertenece a cada temporada, con su cargo, permiso, posición y dorsal. |
| `invitaciones` | Los códigos de invitación, con su caducidad y quién los usó. |
| `actividades` | Entrenamientos, partidos, reuniones y desplazamientos de la agenda. |
| `asistencias` | Quién va a cada actividad, quién está convocado y el orden de la lista de espera. |
| `actas`, `estadisticas_partido`, `votos_mvp` | El resultado de cada partido, los goles y asistencias de cada jugador y los votos al MVP. |
| `gastos` | Los gastos compartidos y quién los pagó. |
| `repartos` | Cuánto le corresponde a cada participante de un gasto. |
| `rectificaciones_gasto` | El historial de cambios y borrados de gastos. |
| `cuotas` | Los cobros que crea la responsable. |
| `cargos_cuota` | Lo que cada miembro debe de cada cuota. |
| `pagos` | Los pagos de cuotas y saldos, con su método y su estado; los de tarjeta guardan su sesión de Stripe. |
| `salidas_caja` | Lo que sale de la caja: gastos del equipo y devoluciones. |
| `fichas_documentos` | Los datos de cada documento subido. |
| `calendarios` | El enlace privado de cada persona para suscribir la agenda. |
| `documentos`, `estado_invitaciones`, `saldos` | Vistas calculadas a partir de las tablas anteriores. |
