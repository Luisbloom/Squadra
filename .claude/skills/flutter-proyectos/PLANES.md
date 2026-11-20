# Planes por módulos

## Proyecto nuevo con base de datos

El orden importa: la base de datos se define antes que la app, y el plan se hace conociendo las tablas reales.

1. **Crear el SQL con los requisitos.** Lee los requisitos y escribe `supabase/schema.sql` con las tablas, restricciones, RLS, políticas, buckets y triggers que pide, siguiendo [SUPABASE.md](SUPABASE.md). Que se pueda ejecutar varias veces sin errores.
2. **Ejecutarlo en Supabase.** El usuario lo pega en el SQL Editor y pulsa Run. Después compruébalo: si el agente tiene el servidor MCP de Supabase, con `list_tables`, consultas `select` y `get_advisors`; si no, pide al usuario que revise las tablas y los avisos de seguridad en el panel.
3. **Crear el proyecto en VS Code.** `flutter create <nombre>` (minúsculas y guiones bajos) y añadir `supabase_flutter` y la configuración de Supabase.
4. **Planificar sin programar.** Con los requisitos y el `schema.sql` del paso 1 delante, investiga sin escribir código y propone el plan por módulos. Usa el modo plan del agente si lo tiene (en Claude Code, Plan Mode); si no, presenta el plan y espera la aprobación del usuario antes de tocar archivos. Usa exactamente los nombres de tablas y columnas del SQL. Cada requisito debe quedar cubierto por al menos un módulo.
5. **Guardar e implementar.** Cuando el usuario apruebe el plan, guárdalo en `docs/plan.md` con la plantilla de abajo. Después ejecútalo módulo a módulo como dice «Ejecución automática»: cada uno se implementa, se integra con lo anterior y se verifica antes de pasar al siguiente.

Si los requisitos cambian la base de datos más adelante, actualiza primero `schema.sql`, pide que se ejecute de nuevo y después ajusta el plan y el código.

## Cómo partir el trabajo

Un buen módulo:

- **Hace una sola cosa** que se puede nombrar en pocas palabras: «modelo `Elemento`», «pantalla de detalle», «tabla `perfiles` con RLS», «Dockerfile + Nginx».
- **Se puede terminar y comprobar solo**, sin esperar a otros módulos sin hacer. Si necesita datos que aún no existen, usa datos de ejemplo o un servicio falso.
- **Toca pocos archivos**, idealmente una carpeta o una capa (modelo, servicio, pantalla, widget, base de datos, despliegue).
- **Tiene su comprobación**: un test, `flutter analyze`, una consulta de lectura en Supabase o abrir la app y hacer algo concreto.

Orden habitual en una app Flutter: modelo → servicio de datos → widgets → pantallas → navegación → persistencia o backend → tema y diseño → tests y documentación → despliegue.

Si un módulo crece (más de un archivo grande o más de una responsabilidad), pártelo en dos antes de empezarlo.

## Plantilla de `docs/plan.md`

```markdown
# Plan · <nombre del proyecto>

Objetivo: <qué hace la app, en una frase>
Restricciones: <paquetes permitidos, gestión del estado, estructura obligatoria…>

## Módulo 1 · <nombre>
- **Objetivo:** <qué queda funcionando al terminar>
- **Archivos:** `lib/...`, `test/...`
- **Depende de:** ninguno
- **Comprobación:** <test, comando o prueba manual concreta>
- [ ] Hecho

## Módulo 2 · <nombre>
- **Objetivo:** ...
- **Archivos:** ...
- **Depende de:** Módulo 1
- **Comprobación:** ...
- [ ] Hecho

## Siguiente paso
<una sola acción concreta: el próximo módulo o lo que falta del actual>

## Decisiones
- <decisión tomada y por qué, para no volver a discutirla>

## Errores encontrados
| Error | Intento | Resultado |
| --- | --- | --- |
| <mensaje o síntoma> | <qué se probó> | <funcionó / no funcionó y por qué> |

## Pendiente del usuario
- [ ] <lo que solo puede hacer el usuario: claves, paneles, capturas, revisar…>
```

## Al terminar cada módulo

1. Verifica: `dart format lib test`, `flutter analyze`, `flutter test`.
2. Marca la casilla del módulo, anota cualquier decisión nueva en «Decisiones» y reescribe «Siguiente paso».
3. Haz el commit del módulo (con el permiso dado al empezar; si no lo hay, propón el mensaje y espera):
   - Mensaje en español que diga qué cambia, por ejemplo `Añade la pantalla de detalle con edición y borrado`.
   - Solo los archivos de ese módulo; revisa con `git status` que no entra nada de `build/`, `.dart_tool/` ni ningún secreto.
   - El autor es el usuario: sin `Co-Authored-By`, sin «Generated with» ni menciones a la IA en el mensaje.
4. Resume en dos o tres líneas qué se hizo y cómo se comprobó, y continúa con el siguiente módulo salvo que toque un punto de parada.

## Cuando algo falla

- Apunta cada error en «Errores encontrados» con lo que se probó, para no repetir un intento que ya falló.
- No repitas la misma solución: si un enfoque falla dos veces, cambia de enfoque (otra API, leer la documentación o el código del paquete, revisar los logs).
- Si tras tres enfoques distintos sigue fallando, para y explica al usuario qué se ha probado y qué opciones quedan.
- Antes de una decisión importante, vuelve a leer el plan para no perder el objetivo.

## Ejecución automática

Con el plan aprobado, avanza solo, módulo a módulo:

1. Al empezar, pregunta una sola vez si puedes hacer el commit de cada módulo verificado.
2. Para cada módulo sin marcar, en orden:
   - **Si puedes lanzar subagentes**, delega el módulo en uno nuevo, con el contexto limpio: dale la ruta de `docs/plan.md`, el módulo concreto, esta skill y la orden de implementarlo, verificarlo y devolver los archivos tocados y el resultado de las comprobaciones. La sesión principal revisa ese resultado, marca el plan y hace el commit. Nunca dos módulos a la vez.
   - **Si no puedes**, hazlo en la sesión principal.
3. Tras cada módulo, un resumen de dos o tres líneas, y sigue con el siguiente.

**Puntos de parada** (para, explica y espera al usuario):

- Hay que aplicar SQL o migraciones, o hace falta algo que solo puede hacer el usuario: claves, paneles, iniciar sesión en un servicio.
- El módulo toca algo delicado: inicio de sesión y permisos, borrado de datos, pagos o despliegue a producción. Hazlo, verifícalo y para para que lo revise antes de seguir.
- Una comprobación sigue fallando tras tres enfoques distintos (ver «Cuando algo falla»).
- Los requisitos no dejan claro algo que cambia el resultado.
- El plan está terminado.

Si el usuario pide ir paso a paso, para después de cada módulo.

## Sesiones y otros usos de los agentes

- Si la sesión principal se hace muy larga, deja el plan al día y recomienda abrir una nueva: arrancará con «Sigue con el plan».
- Otros usos de los subagentes: buscar en mucho código y traer solo la respuesta; revisar con ojos frescos un módulo delicado; tareas independientes en paralelo que no tocan los mismos archivos; una segunda opinión cuando hay un atasco (por ejemplo, el plugin de Codex desde Claude Code).

## Retomar el trabajo

Lee `docs/plan.md` (empieza por «Siguiente paso» y «Errores encontrados»), comprueba con `git status` o leyendo los archivos que lo marcado como hecho está de verdad hecho, y continúa por el primer módulo sin marcar. Si el contexto se ha vuelto muy largo, deja el plan al día antes de seguir.
