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

Todo el código está en Git con commits pequeños, escritos en español por la IA y revisados antes de subirlos.

---

## 2. Cómo se trabajó

1. **El enunciado como fuente de verdad.** Se guardó en `docs/requisitos.md`, de forma que cualquier sesión nueva de IA pudiera releerlo, junto con las equivalencias de la variante 4 (viaje → temporada; propietario, editor y lector → responsable, entrenador o capitán y jugador).
2. **Plan por módulos** en `docs/plan.md`, con un criterio de aceptación verificable para cada módulo. La IA marcaba un módulo como hecho solo después de comprobarlo.
3. **El autor decide, la IA propone y ejecuta.** Las decisiones de producto (a quién llega el dinero, Stripe en modo prueba, el estilo visual, qué entra en la entrega) las tomó el autor; la IA presentaba opciones con su recomendación.
4. **Verificación antes de dar algo por bueno:** análisis estático, pruebas automáticas, pruebas contra el Supabase real y capturas de la app funcionando.
5. **Diseño con maquetas primero.** Las pantallas importantes se diseñaron en maquetas que el autor aprobó o descartó antes de tocar el código.
6. **Memoria entre sesiones.** Al final de cada sesión, un resumen (temas, lo hecho, aprendizajes y próximos pasos) en un cuaderno de Obsidian, para retomar sin perder contexto.

---

## 3. Cronología

| Fecha | Herramienta | Qué hizo la IA | Qué decidió el autor |
|---|---|---|---|
| 19/11 | Claude | Preparó el proyecto: el prompt de arranque con el enunciado completo, la carpeta, las skills y los MCP de Dart y Supabase. Analizó riesgos: Realtime, sesiones caducadas, invitaciones, reparto en céntimos | Elegir la variante 4 «Temporada de Club» y el nombre **Squadra**; activar RLS automático en Supabase |
| 20/11 | Codex | Primera versión: arranque, cuentas, temporadas, invitaciones, equipo y agenda, con SQL completo (RLS, funciones, reparto, bucket privado) | Usar Claude como herramienta principal y Codex como segunda opinión |
| 23/11 | Claude | Auditoría de lo hecho por Codex: compilaba y los tests pasaban, pero **todo se había probado contra un PostgreSQL local** y el Supabase real estaba vacío. Rehízo el plan en módulos, aplicó y registró las migraciones reales, creó cuentas de prueba y la primera prueba real (invitaciones, Realtime, permisos). Gastos con reparto en céntimos | Quitar una portada de club con datos inventados; aprobar el plan por módulos y la primera dirección de diseño |
| 24/11 | Claude | Estética nueva en toda la app (carpeta del entrenador, cartas, menú tipo videojuego), documentos con subida en tres pasos y la ampliación de liquidación de saldos con pruebas reales | Elegir entre varias maquetas cada pantalla; que el dinero pase por un tesorero en vez de pagos cruzados |
| 25/11 | Claude | Tesorería completa: pagos, caja, cuotas, Stripe Checkout con webhook firmado, avisos con Resend y recordatorios con pg_cron | **Stripe y Resend obligatorios** (requisito del profesor), Stripe en modo prueba, «todo al equipo» y pagar siempre el importe exacto |
| 26-28/11 | Claude | Asistencia y convocatoria, recibos de tarjeta con reintento, fotos de perfil con encuadre, alineación por partido, gastos compartidos y escudo de la temporada | Revisar cada pantalla con capturas y pedir ajustes |
| 30/11 | Codex | Revisión exhaustiva del proyecto: señaló que la demo no era reproducible, faltaban reembolsos y rectificación de gastos, había errores que se tragaban en silencio y la firma de Android era la de depuración. Empezó a corregirlo y **se quedó sin créditos a medias** | Pedir que se corrigiera todo lo encontrado |
| 30/11 | Claude | Retomó el trabajo de Codex desde su transcripción: terminó y verificó las correcciones, aplicó las migraciones pendientes y organizó 9 commits por funcionalidad. Pantalla de acceso con explicación de la app, documentación con capturas, secretos en `.env` comprobados contra producción, rotación de la clave de Resend, dos fallos corregidos con su prueba, demo local reproducible y plan cerrado | Elegir el diseño de la pantalla de acceso, autorizar cada publicación y cada cambio en producción, y la estructura final de la documentación |

En total, 114 commits entre el 20 y el 30 de noviembre de 2026, a los que se suma el de esta documentación.

---

## 4. Cómo se comprobó lo que hacía la IA

La IA escribe código que parece correcto y no siempre lo es, así que nada se dio por bueno sin una prueba:

- **Pruebas automáticas** en cada módulo: 114 de widget y unidad, 5 de pagos y correo, 5 archivos SQL y 2 recorridos contra Supabase real.
- **Contra el sistema real, no contra un simulacro.** Tras descubrir que la primera versión solo se había probado en local, cada módulo se comprobó contra el Supabase alojado con varias cuentas: un lector que intenta escribir, una cuenta ajena que intenta descargar, dos sesiones que se ven en directo.
- **Pruebas que fallan sin el arreglo.** Al corregir un fallo, se comprobaba que la prueba nueva fallaba con el código anterior.
- **Capturas de la app real** para revisar el diseño frente a la maqueta.
- **Huellas SHA-256** para confirmar que las claves locales eran las de producción sin cambiar nada.
- **Seguir el README desde un clon limpio** del repositorio para confirmar que la entrega se puede reproducir.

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

---

## 6. Qué decidió y aportó el autor

- **El producto:** la variante, el nombre, las funciones extra (asistencia, convocatoria, alineación, cartas, tesorería) y su orden de prioridad.
- **El modelo de dinero:** que todo pase por la caja del equipo y que Stripe se use en modo prueba.
- **El diseño:** elegir entre las maquetas cada pantalla, pedir correcciones viendo la app real y decidir que la estética de una maqueta aprobada se respeta tal cual.
- **El control de lo que sale fuera:** cada despliegue a producción, cada migración aplicada, cada clave creada o borrada y cada publicación se hicieron con su autorización explícita.
- **La revisión cruzada:** pedir a Codex una revisión independiente del trabajo de Claude y exigir que los fallos encontrados se corrigieran.

---

## 7. Aprendizajes

- **Una IA puede dar por probado algo que no lo está.** Hay que exigir pruebas contra el sistema real y comprobar el resultado, no el informe.
- **Dos IA a la vez sobre el mismo código se pisan.** Funciona mejor una que ejecuta y otra que revisa.
- **El enunciado y el plan en el repositorio** hacen que cada sesión nueva arranque con el contexto correcto.
- **Con el diseño, una maqueta aprobada vale más que una descripción:** ante la duda, la IA debe enseñar capturas pronto en vez de iterar a ciegas.
- **La seguridad tiene que estar en la base de datos**, no en la app: la IA tiende a poner la regla en la interfaz y hay que llevarla al servidor y probarla con peticiones directas.
- **Las claves nunca pasan por el chat ni por Git:** se guardan en `.env` fuera del repositorio y se verifican por huella.
