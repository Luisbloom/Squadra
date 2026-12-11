# Recorrido de uso de Squadra

Este documento enseña la aplicación tal como la usaría un equipo, de principio a fin. Al final hay una captura de las tablas de la base de datos en Supabase.

Las capturas se hicieron el 11 de diciembre de 2026 sobre la demo local, con la versión de ese día y los datos de muestra de la «Liga de invierno 2026-27». Aparecen tres personas: **Lucía**, responsable del equipo; **Marcos**, un jugador al que se invita; y **Ana**, la capitana.

La documentación técnica completa está en [DOCUMENTACION.md](DOCUMENTACION.md).

## Índice

1. [Entrar en Squadra](#1-entrar-en-squadra)
2. [Mis temporadas](#2-mis-temporadas)
3. [Crear una temporada](#3-crear-una-temporada)
4. [Invitar al equipo](#4-invitar-al-equipo)
5. [Unirse con el código](#5-unirse-con-el-código)
6. [Portada de la temporada](#6-portada-de-la-temporada)
7. [Agenda: crear una actividad](#7-agenda-crear-una-actividad)
8. [Confirmar asistencia](#8-confirmar-asistencia)
9. [Convocatoria y alineación](#9-convocatoria-y-alineación)
10. [Gastos compartidos](#10-gastos-compartidos)
11. [Tesorería](#11-tesorería)
12. [Documentos](#12-documentos)
13. [Mi perfil](#13-mi-perfil)
14. [En el móvil](#14-en-el-móvil)
15. [Una cuenta sin temporadas](#15-una-cuenta-sin-temporadas)
16. [La base de datos en Supabase](#16-la-base-de-datos-en-supabase)

---

## 1. Entrar en Squadra

Al abrir `squadra.lmpablos.com` se ve la landing, que explica qué es Squadra. «Entrar» lleva al acceso (`/entrar`) y «Crea tu equipo» a la ficha de inscripción (`/alta`). En la app de Android se empieza directamente en el acceso.

![Landing de Squadra en el navegador](capturas/recorrido/00-landing.jpg)

En el acceso se entra con correo y contraseña o con Google. Desde aquí también se recupera la contraseña, y el logo de arriba vuelve a la landing.

![Pantalla de acceso](capturas/recorrido/01-acceso.jpg)

Quien no tiene cuenta pulsa «Crear una cuenta» y rellena la ficha de inscripción: nombre visible, correo y contraseña. La carta de jugador de arriba se va rellenando con el nombre mientras se escribe.

![Ficha de inscripción para crear una cuenta](capturas/recorrido/02-crear-cuenta.jpg)

## 2. Mis temporadas

Lucía entra con su cuenta. La primera pantalla reúne sus temporadas. La que tiene la cita más cercana va en grande, con el próximo partido, su cargo, los miembros, lo gastado y su saldo. Debajo, «Lo que viene» lista las próximas actividades de todas sus temporadas. A los lados están los accesos para crear una temporada, unirse con un código y ver las archivadas.

![Mis temporadas](capturas/recorrido/03-mis-temporadas.jpg)

## 3. Crear una temporada

En «Nueva temporada» Lucía crea la «Copa de primavera 2027». Rellena el nombre, el equipo, la sede y las fechas de inicio y fin, y añade una descripción. A la izquierda se ve cómo quedará el bloque en Mis temporadas. Quien crea la temporada pasa a ser su responsable.

![Formulario de nueva temporada](capturas/recorrido/04-nueva-temporada.jpg)

Al crearla se abre su portada, todavía vacía: sin actividades, sin gastos y con una sola integrante.

![Temporada recién creada](capturas/recorrido/05-temporada-creada.jpg)

## 4. Invitar al equipo

En Plantilla, «Invitar al equipo» pide el correo de la persona y el cargo que tendrá: jugador, capitán o entrenador. El cargo fija lo que puede hacer en la temporada.

![Invitar al equipo](capturas/recorrido/06-invitar.jpg)

La invitación genera un código corto de un solo uso que caduca a los siete días, con su QR para escanearlo con la cámara del móvil. Squadra intenta enviarlo por correo, y el código y el enlace también se pueden copiar y compartir a mano.

![Invitación creada con su código](capturas/recorrido/07-invitacion-creada.jpg)

## 5. Unirse con el código

Marcos entra con su cuenta, pulsa «Unirse con código» en Mis temporadas y pega el código. La invitación solo vale para la cuenta del correo invitado.

![Unirse con el código de invitación](capturas/recorrido/08-unirse.jpg)

Al aceptar ve su carta de «¡Nuevo fichaje!» y entra en el vestuario de la temporada.

![Nuevo fichaje](capturas/recorrido/09-nuevo-fichaje.jpg)

## 6. Portada de la temporada

Lucía vuelve a la «Liga de invierno 2026-27», que ya tiene datos. La portada resume cada sección en un bloque:

- **Plantilla**, con la alineación del último partido.
- **Agenda**, con el próximo partido y la cuenta atrás.
- **Gastos compartidos.**
- **Tesorería**, con el saldo de Lucía y cuántos miembros están al día.
- **Documentos.**

![Portada de la temporada](capturas/recorrido/10-inicio-temporada.jpg)

## 7. Agenda: crear una actividad

La Agenda enseña el próximo partido y, debajo, las actividades día a día. Se pueden filtrar por día y por categoría.

![Agenda de la temporada](capturas/recorrido/11-agenda.jpg)

Lucía crea un entrenamiento táctico para el miércoles. Indica la categoría, el título, la fecha, las horas, el pabellón, la dirección y el equipamiento.

![Formulario de nueva actividad](capturas/recorrido/12-nueva-actividad.jpg)

La actividad queda guardada. Al filtrar por su día se ve con todos sus datos, el enlace «Cómo llegar» y los botones «Voy» y «No voy».

![Actividad creada](capturas/recorrido/13-actividad-creada.jpg)

## 8. Confirmar asistencia

Marcos abre el partido del lunes contra CD Las Acacias y pulsa «Voy». Su respuesta queda marcada y, como hay plazas, entra directamente en la convocatoria.

![El jugador confirma que va](capturas/recorrido/14-asistencia-jugador.jpg)

Lucía tenía la Agenda abierta en otra sesión. Sin recargar, el contador del partido pasa a «Asisten: 1». La Agenda se sincroniza en tiempo real con Supabase Realtime.

![La agenda de la responsable se actualiza sola](capturas/recorrido/15-agenda-en-directo.jpg)

## 9. Convocatoria y alineación

Ana y Lucía también confirman. El menú «Convocatoria» del partido enseña a los convocados (3 de 14) y desde él la responsable puede sacar a alguien o volver a convocarlo. A quien no ha respondido no se le puede convocar.

![Convocatoria del partido](capturas/recorrido/16-convocatoria.jpg)

En Plantilla, la pestaña «Próximo partido» enseña la pista. «Completar alineación» coloca a los convocados en su posición: Ana de pívot, Marcos de ala y Lucía de portera. Arriba se ve el recuento: 3 de 5 en pista y 3 de 14 convocados.

![Alineación del próximo partido](capturas/recorrido/17-alineacion.jpg)

Con la convocatoria llena (14), quien marca «Voy» entra en una lista de espera y ocupa la primera plaza que quede libre. Después del partido, el cuerpo técnico rellena el acta y los convocados votan al MVP durante 24 horas. Con el acta guardada, la convocatoria queda fija y desaparecen los botones «Voy» y «No voy». Lo explica, con capturas, la [documentación](DOCUMENTACION.md#25-acta-del-partido-y-mvp).

La pestaña «Equipo completo» lista a todos los miembros con su cargo y su permiso. Desde aquí la responsable cambia cargos y edita las cartas.

![Equipo completo](capturas/recorrido/18-equipo-completo.jpg)

## 10. Gastos compartidos

La sección Gastos suma lo que el equipo ha pagado de su bolsillo.

![Gastos compartidos, todavía vacíos](capturas/recorrido/19-gastos.jpg)

Lucía registra 10 € en petos nuevos. Indica quién pagó y la categoría, y lo reparte a partes iguales entre Lucía, Ana y Marcos. La app calcula cada parte al céntimo: 3,34 € + 3,33 € + 3,33 €. El reparto también puede ser personalizado.

![Formulario de nuevo gasto con su reparto](capturas/recorrido/20-nuevo-gasto.jpg)

El gasto aparece en la lista y el total sube a 10,00 €.

![Gasto guardado](capturas/recorrido/21-gasto-guardado.jpg)

«Exportar CSV» descarga un archivo que se abre en Excel. Tiene una fila por participante de cada gasto y, al final, el resumen de saldos con el estado de cada miembro: «Pagado», «Devuelto», «Al día» o «Pendiente».

![Exportar los gastos a CSV](capturas/recorrido/22-exportar-csv.jpg)

## 11. Tesorería

Tesorería tiene tres pestañas. En **Cobros**, la responsable ve las cuotas del equipo y cuánto se ha cobrado de cada una.

![Cobros de la temporada](capturas/recorrido/23-tesoreria-cobros.jpg)

«Nuevo cobro» abre un panel, con el mismo estilo que el resto de formularios, para crear una cuota con el concepto, el importe por persona (o uno distinto para cada uno), la fecha límite y a quién se cobra. Con 15 € de arbitraje a trece personas, la app avisa de que se cobrarán 195 € en total.

![Formulario de nuevo cobro](capturas/recorrido/24-nuevo-cobro.jpg)

**Gastos y saldos** enseña el saldo de cada miembro. Lucía adelantó los 10 € de los petos, así que tiene 6,66 € a su favor. «Cobrar saldos» convierte lo que deben los demás en un cobro.

![Gastos y saldos](capturas/recorrido/25-gastos-y-saldos.jpg)

**Caja** resume el dinero del equipo: lo que hay en caja, lo cobrado, lo gastado y lo que queda por cobrar.

![Caja del equipo](capturas/recorrido/26-caja.jpg)

Marcos ve su propia tesorería: tiene que pagar 57 € y cada cuota pendiente tiene su botón «Pagar con tarjeta». El pago se hace en Stripe Checkout y el recibo llega por correo con Resend.

![Tesorería vista por un jugador](capturas/recorrido/27-tesoreria-jugador.jpg)

## 12. Documentos

En Documentos el equipo guarda archivos PDF, JPEG o PNG de hasta 10 MB. Se almacenan en Supabase Storage y solo los miembros de la temporada pueden verlos.

![Documentos del equipo, todavía vacíos](capturas/recorrido/28-documentos.jpg)

Lucía sube un PDF y le pone título y categoría.

![Datos del documento antes de subirlo](capturas/recorrido/29-subir-documento.jpg)

El documento queda guardado en la carpeta del equipo.

![Documento subido](capturas/recorrido/30-documento-subido.jpg)

## 13. Mi perfil

En «Mi perfil» cada persona elige la foto de su carta, la encuadra y cambia su nombre visible. También ve todas sus temporadas con su cargo y puede cerrar sesión. Desde aquí, además, comparte su carta como imagen, suscribe la agenda al calendario del móvil, activa los avisos push y, en «Privacidad», lee los textos legales o elimina su cuenta.

![Mi perfil](capturas/recorrido/31-perfil.jpg)

## 14. En el móvil

La misma app se adapta a la pantalla del móvil. Mis temporadas se apilan en una columna.

![Mis temporadas en el móvil](capturas/recorrido/32-movil-temporadas.jpg)

Dentro de una temporada, las secciones pasan a una barra inferior.

![Portada de la temporada en el móvil](capturas/recorrido/33-movil-inicio.jpg)

## 15. Una cuenta sin temporadas

Nora tiene cuenta pero no es miembro de ninguna temporada, así que no ve los datos de este equipo. Solo puede crear una temporada o unirse con un código. La seguridad a nivel de fila (RLS) de Supabase garantiza que nadie lea una temporada de la que no forma parte.

![Una cuenta ajena no ve las temporadas de otros](capturas/recorrido/34-cuenta-ajena.jpg)

## 16. La base de datos en Supabase

Estas son las tablas del esquema `public` en Supabase Studio, con el número de columnas y filas tras el recorrido.

![Tablas de la base de datos en Supabase](capturas/recorrido/35-supabase-tablas.jpg)

| Tabla | Qué guarda |
| --- | --- |
| `temporadas` | Cada liga o torneo: nombre, equipo, sede, fechas y escudo. |
| `perfiles` | El nombre visible y la foto de cada usuario. |
| `miembros` | Quién pertenece a cada temporada, con su cargo, permiso, posición y dorsal. |
| `invitaciones` | Los códigos de invitación, con su caducidad y quién los usó. |
| `actividades` | Entrenamientos, partidos, reuniones y desplazamientos de la agenda. |
| `asistencias` | Quién va a cada actividad y quién está convocado. |
| `gastos` | Los gastos compartidos y quién los pagó. |
| `repartos` | Cuánto le corresponde a cada participante de un gasto. |
| `rectificaciones_gasto` | El historial de cambios y borrados de gastos. |
| `cuotas` | Los cobros que crea la responsable. |
| `cargos_cuota` | Lo que cada miembro debe de cada cuota. |
| `pagos` | Los pagos de cuotas y saldos, con su método y su estado; los de tarjeta guardan su sesión de Stripe. |
| `salidas_caja` | Lo que sale de la caja: gastos del equipo y devoluciones. |
| `fichas_documentos` | Los datos de cada documento subido. |
| `documentos`, `estado_invitaciones`, `saldos` | Vistas calculadas a partir de las tablas anteriores. |
