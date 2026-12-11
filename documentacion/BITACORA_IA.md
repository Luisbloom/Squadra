# Squadra · Bitácora de uso de la IA

Registro de cómo se ha usado la inteligencia artificial para desarrollar Squadra: con qué herramientas, qué hizo la IA y qué decidió el autor en cada etapa, cómo se comprobó lo que generaba, qué errores cometió y cómo se corrigieron.

La documentación de la app está en [DOCUMENTACION.md](DOCUMENTACION.md).

---

## 1. Herramientas

| Herramienta | Para qué se usó |
|---|---|
| **Claude Code** (Anthropic), en la terminal | Herramienta principal: planificación por módulos, SQL y migraciones, código Flutter, pruebas, revisión, despliegue y documentación |
| **Codex** (OpenAI) | Primera versión del proyecto (20/11) y una revisión exhaustiva con correcciones (30/11). Se usó como segunda opinión, nunca a la vez que Claude sobre el mismo código |
| **Skills de Claude Code** | Normas de trabajo propias para proyectos Flutter (`flutter-proyectos`: planificar por módulos, verificar antes de dar algo por hecho, commits pequeños en español), Supabase, buenas prácticas de PostgreSQL, diseño de interfaces, pruebas y auditoría de seguridad |
| **MCP de Dart y Flutter** | Análisis, pruebas y recarga de la app desde la IA |
| **MCP de Supabase** | Consultar tablas, aplicar migraciones, leer los registros de las funciones y comprobar el estado real del proyecto |
| **Claude in Chrome** | Revisar paneles (Supabase, Stripe, Resend, Google Cloud) y la app publicada, y hacer capturas para la documentación |
| **Artifacts de Claude** | Maquetas visuales para elegir el diseño antes de programarlo |
| **Chrome sin interfaz + CDP** | Capturas automáticas de la app web, sin la extensión |


---

## 2. Cómo se trabajó

1. **Los requisitos como fuente de verdad.** Se guardaron en `docs/requisitos.md`, de forma que cualquier sesión nueva de IA pudiera releerlos: qué es una temporada y qué puede hacer el responsable, el entrenador o capitán y el jugador.
2. **Plan por módulos** en `docs/plan.md`, con un criterio de aceptación verificable para cada módulo. La IA marcaba un módulo como hecho solo después de comprobarlo.
3. **El autor decide, la IA propone y ejecuta.** Las decisiones de producto (a quién llega el dinero, Stripe en modo prueba, el estilo visual, qué funciones entran) las tomó el autor; la IA presentaba opciones con su recomendación.
4. **Verificación antes de dar algo por bueno:** análisis estático, pruebas automáticas, pruebas contra el Supabase real y capturas de la app funcionando.
5. **Diseño con maquetas primero.** Las pantallas importantes se diseñaron en maquetas que el autor aprobó o descartó antes de tocar el código.
6. **Memoria entre sesiones.** Al final de cada sesión, un resumen (temas, lo hecho, aprendizajes y próximos pasos) en un cuaderno de Obsidian, para retomar sin perder contexto.

---

## 3. Cronología

| Fecha | Herramienta | Qué hizo la IA | Qué decidió el autor |
|---|---|---|---|
| 19/11 | Claude | Preparó el proyecto: el prompt de arranque con los requisitos completos, la carpeta, las skills y los MCP de Dart y Supabase. Analizó riesgos: Realtime, sesiones caducadas, invitaciones, reparto en céntimos | Elegir la idea, una app para la temporada de un equipo de fútbol sala, y el nombre **Squadra**; activar RLS automático en Supabase |
| 20/11 | Codex | Primera versión: arranque, cuentas, temporadas, invitaciones, equipo y agenda, con SQL completo (RLS, funciones, reparto, bucket privado) | Usar Claude como herramienta principal y Codex como segunda opinión |
| 23/11 | Claude | Auditoría de lo hecho por Codex: compilaba y los tests pasaban, pero **todo se había probado contra un PostgreSQL local** y el Supabase real estaba vacío. Rehízo el plan en módulos, aplicó y registró las migraciones reales, creó cuentas de prueba y la primera prueba real (invitaciones, Realtime, permisos). Gastos con reparto en céntimos | Quitar una portada de club con datos inventados; aprobar el plan por módulos y la primera dirección de diseño |
| 24/11 | Claude | Estética nueva en toda la app (carpeta del entrenador, cartas, menú tipo videojuego), documentos con subida en tres pasos y la ampliación de liquidación de saldos con pruebas reales | Elegir entre varias maquetas cada pantalla; que el dinero pase por un tesorero en vez de pagos cruzados |
| 25/11 | Claude | Tesorería completa: pagos, caja, cuotas, Stripe Checkout con webhook firmado, avisos con Resend y recordatorios con pg_cron | Cobros con Stripe y correos con Resend, Stripe en modo prueba, «todo al equipo» y pagar siempre el importe exacto |
| 26-28/11 | Claude | Asistencia y convocatoria, recibos de tarjeta con reintento, fotos de perfil con encuadre, alineación por partido, gastos compartidos y escudo de la temporada | Revisar cada pantalla con capturas y pedir ajustes |
| 30/11 | Codex | Revisión exhaustiva del proyecto: señaló que la demo no era reproducible, faltaban reembolsos y rectificación de gastos, había errores que se tragaban en silencio y la firma de Android era la de depuración. | Pedir una auditoria completa de la app para situar los errores. |
| 30/11 | Claude | Retomó el trabajo de Codex desde la memoria de obsidian: terminó y verificó las correcciones, aplicó las migraciones pendientes. Pantalla de acceso con explicación de la app, documentación con capturas, secretos en `.env` comprobados contra producción, rotación de la clave de Resend, dos fallos corregidos con su prueba, demo local reproducible y plan cerrado | Elegir el diseño de la pantalla de acceso, autorizar cada publicación y cada cambio en producción, y la estructura final de la documentación |
| 01/12 | Claude | Exportación de gastos a CSV como ampliación opcional, la temporada abierta guardada en la URL de la web y el recorrido de uso con 35 capturas | Elegir la ampliación opcional y revisar el recorrido |
| 03/12 | Claude | Ampliación: lista de espera con promoción automática, acta del partido, voto al MVP, cartas con estadísticas, compartir la carta, calendario .ics y avisos push en la web y en Android. Auditoría 360 con pruebas de carga y concurrencia en k6 y flujo de ramas con `preproduccion` | Diseñar la historia de la ampliación («me apunto → entro desde la lista de espera → juego → me votan MVP → mi carta sube»), crear el proyecto de Firebase y autorizar cada despliegue |
| 04/12 | Claude | Correcciones de la auditoría (H-11 a H-14), parte legal (textos, aceptación en el registro y borrado de cuenta con anonimización) y buzón de privacidad con Resend | Descartar lo que exigía planes de pago, restringir la clave de Firebase a la app firmada |
| 09/12 | Claude | Repaso final: demo local regenerada con todas las pruebas en verde y documentación al día. Recibos en PDF, pruebas de intrusión (corrige textos sin tope, H-22), avisos push en `privado` y correos sin dominios reservados (H-23) | Qué entra en la versión final |
| 10/12 | Claude | Administrador con panel de administración completo (cifras, gráficas, tablas, bloqueo de cuentas, registro de acciones y estado del sistema) y conservación legal de pagos y recibos (6 años) | Ampliado después a control total: eliminar cuentas y temporadas, editar temporadas, plantillas, actividades y rol de administrador, con confirmación escribiendo ELIMINAR (Edge Function `admin`) | Panel aparte sin tocar la RLS (opción elegida frente a hacerlo dueño de todas las temporadas); cuenta de administrador dada de alta solo en producción |
| 10/12 | Claude | Revisión de seguridad del administrador: sesión viva y cuenta no bloqueada, verificación en dos pasos con app (QR y código) y batería de 58 ataques de inyección SQL contra la demo local | El rol pasa a llamarse «Administrador»; los nombres internos (`superadmins`) se mantienen para no tocar producción |
| 10/12 | Claude | Invitaciones con código corto (8 caracteres) y QR que abre Squadra con el código escrito; el botón del correo lleva al mismo enlace | Los códigos antiguos (UUID) siguen valiendo; la invitación sigue atada al correo invitado |
| 10/12 | Claude | Escaneo 360 de seguridad con ataques locales: corregidas la inyección en el calendario (caracteres sin escapar), el agotamiento del cupo de correo (200 correos al día desde una cuenta) y la contraseña mínima (8) | Validado con pruebas de ataque; DMARC `p=quarantine`, mínimo de 8 en Auth y token de 15 min aplicados en los paneles |
| 10/12 | Claude | Verificación en dos pasos para toda la app: con solo la contraseña de una cuenta con app de verificación se podía usar la app y borrar la cuenta. Pre-request de PostgREST, políticas restrictivas, comprobación en las funciones y pantalla del código al entrar | Reproducido y bloqueado con ataques locales; probado en el navegador (código erróneo, correcto y recarga) |
| 10/12 | Claude | Cualquier usuario puede activar o quitar la verificación en dos pasos desde «Mi perfil» (reutiliza la pantalla del QR del panel) | Probado en el navegador: activar, salir y entrar con código, y quitar; la política de privacidad lo recoge |
| 10-11/12 | Claude y Codex | Landing pública con la carta de jugador idéntica a la de la app y fotos propias generadas por Codex a partir de un encargo escrito por Claude. Acceso y Mi perfil rediseñados, retoques en toda la app, CSP completa y direcciones profesionales para cada pantalla, con 28 recorridos automáticos en escritorio y móvil | Estilo de la landing (web de comunidad, sin capturas), qué fotos usar, «Desarrollada por…» en el pie, que la raíz sea siempre la landing y que cada pantalla tenga su dirección; autorizar cada publicación |

En total, 114 commits entre el 20 y el 30 de noviembre de 2026 y 162 hasta el 4 de diciembre, sin contar las fusiones de ramas.

---

## 4. Cómo se comprobó lo que hacía la IA

La IA escribe código que parece correcto y no siempre lo es, así que nada se dio por bueno sin una prueba:

- **Pruebas automáticas** en cada módulo: 154 de widget y unidad, 21 archivos SQL, 15 de Deno (en 6 archivos) para las funciones y 2 recorridos contra Supabase real.
- **Contra el sistema real, no contra un simulacro.** Tras descubrir que la primera versión solo se había probado en local, cada módulo se comprobó contra el Supabase alojado con varias cuentas: un lector que intenta escribir, una cuenta ajena que intenta descargar, dos sesiones que se ven en directo.
- **Pruebas que fallan sin el arreglo.** Al corregir un fallo, se comprobaba que la prueba nueva fallaba con el código anterior.
- **Capturas de la app real** para revisar el diseño frente a la maqueta.
- **Huellas SHA-256** para confirmar que las claves locales eran las de producción sin cambiar nada.
- **Seguir el README desde un clon limpio** del repositorio para confirmar que el proyecto se puede reproducir.

---

## 5. Errores de la IA y cómo se corrigieron

| Error | Cómo se detectó | Corrección |
|---|---|---|
| Codex dio por probado el proyecto contra una base de datos local; en el Supabase real no había nada | Auditoría del 23/11 consultando el proyecto real | Migraciones aplicadas y registradas, y pruebas obligatorias contra Supabase real |
| Una portada de club con jugadores, jornada y clasificación inventados | Revisión del autor | Eliminada; la app solo muestra datos reales |
| La pantalla de acceso se rehízo tres veces «adaptándola» en vez de copiar la maqueta aprobada | El autor: «la primera maqueta estaba bien, pon esa» | Se implementó la maqueta tal cual y se guardó como regla de trabajo |
| Agrandar el panel de acceso en pantallas grandes lo dejó desproporcionado | Captura del autor a 1920 px | Panel al tamaño de su contenido y el espacio sobrante para la foto |
| La app avisaba de un «fallo de correo» cuando una cuota no tenía a quién avisar | Prueba real de correo tras cambiar la clave | Misma regla que el servidor, con prueba |
| El botón «Eliminar» aparecía en cuotas que el servidor no deja borrar | Al limpiar datos de prueba | La app usa la regla del servidor, con prueba |
| La demo local no arrancaba la app: solo aceptaba direcciones HTTPS | Al hacer las capturas de esta documentación | HTTP permitido solo para `localhost`, con prueba |
| La demo local fallaba por acentos estropeados y por una primera suscripción de Realtime perdida | Ejecutando la demo desde cero | El script pasa el SQL por archivo y «calienta» Realtime antes de las pruebas |
| `dart format` reformateó archivos que no se habían tocado | Revisando `git status` | Se deshizo; solo se formatean los archivos editados |
| La auditoría encontró que la agenda se releía entera con cada «Voy» y que algunos diálogos sobrevivían al cierre de sesión | Auditoría 360 del 03/12, con agentes independientes | Releer solo la actividad que cambió y cerrar los diálogos con la sesión, cada uno con su prueba |
| El parámetro `?alta` de «Crea tu equipo» se quedaba en la dirección: al cerrar sesión volvía a salir el registro | Revisión 360 pedida por el autor | La app lo lee una vez y lo quita; después, cada paso tiene su dirección (`/alta`, `/entrar`) |
| Unas reglas de `_redirects` hacían que Cloudflare redirigiera `/entrar` a la raíz y «Entrar» devolvía a la landing | Comprobando cada dirección con `curl` justo después de publicar | Quitadas en minutos: el modo SPA de Pages ya sirve todas las rutas |
| Al registrarse, escribir el nombre ponía en rojo el correo y la contraseña sin haberlos tocado | Al rehacer las capturas de la documentación | El formulario de acceso valida como los demás: tras el primer intento de enviar |
| Si la sesión se cerraba con una temporada abierta, la temporada pisaba la dirección del acceso | Barrido de «cagadas» pedido por el autor tras echar en falta una salida a la landing | La pantalla solo escribe la dirección si sigue siendo la suya |
| Tras guardar el acta seguían saliendo «Voy» y «No voy», y pulsarlos daba error porque el servidor ya fija la convocatoria | Revisión a fondo del 11/12, al rehacer las capturas del acta | La app oculta los botones con el acta guardada; la prueba del recorrido lo comprueba |
| «Nuevo cobro» era un diálogo con otro estilo y cortaba la etiqueta «Concepto» | Revisión a fondo del 11/12, mirando las capturas | Pasa a ser un panel como el resto de formularios |
| La demo local no arrancaba tras reiniciar: Windows se había reservado los puertos 55299-55398 | Revisión a fondo del 11/12 | La demo pasa a los puertos 44320-44322, fuera del rango dinámico |
| La demo tenía fechas fijas y, al pasar los días, la agenda se quedaba sin partidos por jugar | Revisión a fondo del 11/12 | Fechas relativas a hoy en los datos de muestra |
| Los asesores de Supabase señalaban cuatro funciones sin `search_path` fijo y tres claves ajenas sin índice; Lighthouse, un `robots.txt` que era la propia web y fotos demasiado grandes en móvil | Revisión a fondo del 11/12 | Migración `20261211090000_indices_y_search_path.sql` con los índices, `robots.txt`, `sitemap.xml` y fotos con varias anchuras. La IA fijó también el `search_path` de las cuatro funciones; al repasar la auditoría se vio que deshacía la mejora de rendimiento de H-05 y se quitó antes de llegar a producción |

---

## 6. Qué decidió y aportó el autor

- **El producto:** la idea, el nombre, las funciones extra (asistencia, convocatoria, alineación, cartas, tesorería) y su orden de prioridad.
- **El modelo de dinero:** que todo pase por la caja del equipo y que Stripe se use en modo prueba.
- **El diseño:** elegir entre las maquetas cada pantalla, pedir correcciones viendo la app real y decidir que la estética de una maqueta aprobada se respeta tal cual.
- **El control de lo que sale fuera:** cada despliegue a producción, cada migración aplicada, cada clave creada o borrada y cada publicación se hicieron con su autorización explícita.
- **La revisión cruzada:** pedir a Codex una revisión independiente del trabajo de Claude y exigir que los fallos encontrados se corrigieran.

---

## 7. Aprendizajes

- **Una IA puede dar por probado algo que no lo está.** Hay que exigir pruebas contra el sistema real y comprobar el resultado, no el informe.
- **Dos IA a la vez sobre el mismo código se pisan.** Funciona mejor una que ejecuta y otra que revisa.
- **Los requisitos y el plan en el repositorio** hacen que cada sesión nueva arranque con el contexto correcto.
- **Con el diseño, una maqueta aprobada vale más que una descripción:** ante la duda, la IA debe enseñar capturas pronto en vez de iterar a ciegas.
- **La seguridad tiene que estar en la base de datos**, no en la app: la IA tiende a poner la regla en la interfaz y hay que llevarla al servidor y probarla con peticiones directas.
- **Publicar no es terminar:** tras cada despliegue hay que comprobar en producción cada dirección y cada flujo, no solo que la compilación haya subido.
- **Las claves nunca pasan por el chat ni por Git:** se guardan en `.env` fuera del repositorio y se verifican por huella.
