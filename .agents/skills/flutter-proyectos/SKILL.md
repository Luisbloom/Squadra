---
name: flutter-proyectos
description: Normas de trabajo, planificación por módulos, flujo de verificación y mapa de skills para los proyectos Flutter de Luis Miguel (apps con Dart, Supabase opcional y despliegue en servidor propio con Docker, Nginx, Tailscale o túneles). Use when starting, planning, continuing, reviewing or deploying any Flutter or Dart project of this user, when a pubspec.yaml or docs/plan.md is present, or when the user mentions Flutter, Dart, Supabase, widgets, pantallas, emulador, flutter run, un plan, módulos, desplegar la app web o publicarla en su VPS o Mac mini.
---

# Proyectos Flutter

Responde siempre en español, con explicaciones sencillas y sin rodeos. Esta skill vale para cualquier agente (Claude Code, Codex…); donde una herramienta solo existe en uno, se indica. Las normas propias de cada proyecto van en su `CLAUDE.md` (Claude Code) o `AGENTS.md` (Codex) y tienen prioridad sobre esta skill.

## Prioridades

1. **Los requisitos del proyecto mandan.** Si hay especificación, issues, diseños o documentación en `docs/`, sus reglas (estructura, paquetes, gestión del estado, convenciones) están por encima de cualquier skill. Si una skill propone algo que choca, aplica solo la parte compatible y dilo en una frase.
2. **Es software real que va a producción.** El código mínimo que resuelve la tarea, pero completo: la validación, el manejo de errores, la seguridad y la accesibilidad nunca se recortan.
3. **Paso a paso cuando se pida.** Haz el paso pedido, explícalo y para; no adelantes trabajo de pasos siguientes.
4. **Nombres en el idioma del proyecto.** Sigue el idioma que ya usan clases, variables y archivos (en estos proyectos, español). No mezcles idiomas.
5. **Secretos fuera del código.** En la app solo van claves públicas (como la publicable de Supabase). Las secretas (Resend, Stripe, APIs externas, `service_role`) se usan solo desde una Edge Function de Supabase o desde el servidor, y la app llama a esa función; se guardan en variables de entorno o en los secretos del servidor. `.env` y similares, en `.gitignore` antes del primer commit. Nunca muestres un secreto en logs ni en mensajes.
6. **Tests al día.** Si un cambio intencionado cambia el comportamiento, actualiza el test y dilo. Nunca borres ni debilites un test para que pase.
7. **Commits en español y a nombre del usuario.** Un commit por módulo terminado y verificado, con un mensaje en español que diga qué cambia. Sin `Co-Authored-By`, sin «Generated with» ni ninguna mención a la IA. Al empezar a ejecutar el plan, pide permiso una vez para hacer el commit de cada módulo verificado; sin ese permiso, propón el mensaje y espera.

## Flujo de trabajo

Antes de cambiar código:

- [ ] Lee los requisitos del proyecto (`README.md`, `docs/`, el issue o la especificación) si existen.
- [ ] Lee los archivos que vas a tocar y quién los usa.
- [ ] Comprueba la API de los paquetes en su código o en la documentación, no de memoria.

Después de cada cambio:

```
dart format lib test
flutter analyze
flutter test
```

`flutter analyze` debe quedar sin avisos y los tests en verde. Si la tarea toca la versión web, compílala con `flutter build web`.

Al escribir pantallas y servicios:

- **Cuatro estados en cada pantalla con datos:** cargando, vacío (con una acción para empezar), error (con «Reintentar») y con datos. Confirmación antes de borrar. Si guardar falla, avisa y no pierdas lo que el usuario escribió.
- **Servicios sustituibles:** cada pantalla recibe su servicio por el constructor, con el real por defecto, para probarla en los tests con uno falso y sin red.

## Proyecto nuevo con base de datos

Sigue siempre este orden (detalle de cada paso en [PLANES.md](PLANES.md#proyecto-nuevo-con-base-de-datos)):

1. **SQL a partir de los requisitos** → `supabase/schema.sql`.
2. **El usuario lo ejecuta en Supabase** (SQL Editor) y se comprueba con consultas de lectura.
3. **Crear el proyecto Flutter** en VS Code con `flutter create`.
4. **Planificar sin programar:** con los requisitos y ese SQL, montar el plan por módulos en modo plan si el agente lo tiene; si no, proponerlo y esperar la aprobación sin escribir código.
5. **Guardar el plan en `docs/plan.md`** y después implementar e integrar módulo a módulo.

## Trabajar por módulos

Todo trabajo de más de un paso se planifica y se ejecuta por módulos pequeños e independientes:

1. **Plan primero.** Antes de escribir código, crea o actualiza `docs/plan.md` partiendo el trabajo en módulos (una pantalla, un servicio, una tabla, un despliegue). Cada módulo dice su objetivo, los archivos que toca, de qué otro depende y cómo se comprueba.
2. **Un módulo cada vez, sin esperar.** Implementa solo el módulo en curso, verifícalo con el flujo de arriba, marca su casilla y pasa al siguiente. Para solo en los puntos de parada. No mezcles módulos en el mismo cambio.
3. **Módulos que encajan.** Cada módulo tiene una sola responsabilidad y se comunica con los demás por una interfaz clara (una clase de servicio, un modelo, un widget con parámetros y callbacks), para poder probarlo y sustituirlo por separado.
4. **El plan es la memoria.** Al retomar el trabajo, en otra sesión o tras compactar el contexto, lee `docs/plan.md` y sigue por el primer módulo sin marcar. Si cambia algo, actualiza el plan antes que el código.
5. **Ejecución automática.** Con el plan aprobado, ejecuta los módulos en orden, cada uno con el contexto limpio (un subagente nuevo por módulo si el agente los tiene), y para solo donde hace falta el usuario. Detalle en [PLANES.md](PLANES.md#ejecución-automática).

Si los requisitos son vagos, primero `spec-driven-development` (qué hay que hacer) y después `planning-and-task-breakdown` (en qué módulos y en qué orden). Plantilla del plan y criterios para partir en módulos: [PLANES.md](PLANES.md).

## Qué skill usar

| Situación | Skill |
| --- | --- |
| Requisitos vagos o proyecto nuevo | `spec-driven-development` |
| Partir el trabajo en módulos ordenados | `planning-and-task-breakdown`, `writing-plans` |
| Ejecutar un plan ya escrito | `executing-plans` |
| La sesión va lenta, confusa o hay que retomar | `context-engineering`, `handoff` |
| Configurar el agente para un proyecto nuevo | `claude-automation-recommender` (solo Claude Code) |
| Pantallas para móvil, tablet y web | `flutter-build-responsive-layout` |
| «RenderFlex overflowed», «unbounded height» | `flutter-fix-layout-issues` |
| Tests de pantalla / de la app completa | `flutter-add-widget-test` / `flutter-add-integration-test` |
| Dejar `flutter analyze` limpio | `dart-run-static-analysis` |
| Modelos con `toJson` / `fromJson` | `flutter-implement-json-serialization` |
| Ver widgets sin lanzar la app | `flutter-add-widget-preview` |
| Organizar un proyecto grande por capas | `flutter-apply-architecture-best-practices` |
| Dirección visual sin aspecto genérico | `design-taste-frontend`, `frontend-design` |
| Inspiración de pantallas y componentes (flutterawesome, fluttergems, Mobbin) | [DISENO.md](DISENO.md) |
| Accesibilidad y crítica de diseño | `design:accessibility-review`, `design:design-critique` (solo Claude Code) |
| Base de datos, auth y Storage | `supabase`, `supabase-postgres-best-practices` |
| Auditoría de seguridad (solo si se pide) | `security-audit` |
| Revisar un cambio antes de cerrarlo | `ponytail-review` (si Ponytail está instalado en el agente) |
| Dockerizar y levantar la web | `multi-stage-dockerfile`, `docker-compose-patterns` |
| Publicar sin abrir puertos | `tailscale`, `cloudflare-one` |
| CI/CD al subir a GitHub | `github-actions-templates` |

## Referencias

- Plantilla de plan por módulos: [PLANES.md](PLANES.md)
- Problemas conocidos de Flutter en Windows: [ENTORNO-WINDOWS.md](ENTORNO-WINDOWS.md)
- Reglas para proyectos con Supabase: [SUPABASE.md](SUPABASE.md)
- Publicar la app en el VPS o en el Mac mini: [DESPLIEGUE.md](DESPLIEGUE.md)
- Referencias e inspiración para el diseño: [DISENO.md](DISENO.md)
- Proyectos con usuarios reales (entornos, migraciones, copias, monitorización, versiones): [PRODUCCION.md](PRODUCCION.md)
