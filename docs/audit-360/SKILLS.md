# Skills y herramientas

## Skills

No se ha instalado ninguna skill nueva. Las oficiales que pide el prompt para las tecnologías del proyecto ya estaban instaladas, en el proyecto (`.claude/skills`) o en el usuario. Instalar otras repetidas solo habría gastado contexto.

| Skill | Procedencia | Dónde | Uso en esta auditoría |
|---|---|---|---|
| `supabase-postgres-best-practices` | supabase/agent-skills | proyecto y usuario | **Cargada.** Guió los índices de claves ajenas, el coste de las funciones por fila en RLS y en columnas calculadas, y los cerrojos consultivos |
| `supabase` | supabase/agent-skills | proyecto y usuario | Base de las consultas con la CLI (`db advisors`, `db query --read-only`) |
| `flutter-proyectos` | del usuario | proyecto | Normas de commits, flujo `format`/`analyze`/`test` y servicios sustituibles |
| `dart-run-static-analysis`, `flutter-add-widget-test` | flutter/agent-plugins | proyecto | Análisis estático y test de widget del formulario de temporada |
| `security-audit` | anthropics | proyecto | Método aplicado a mano: superficie de ataque, autorización y abuso de coste |
| `resend`, `email-best-practices` | resend/resend-skills | usuario | Límites del plan, idempotencia y diferencia entre «aceptado» y «entregado» |
| `webapp-testing` | anthropics/skills | usuario | No usada en esta pasada. Después (10-11/12) sirvió para los 28 recorridos de Playwright y las capturas de la documentación |

**Sin instalar, a propósito:**
- `stripe-best-practices` (stripe/ai): Stripe está solo en modo prueba (`sk_test_` obligatorio en el código) y la revisión del webhook se hizo con su propio test.
- Grafana skills: k6 se usó directamente.
- `impeccable`: ya está instalada, pero esta auditoría no cambia la interfaz.

## Agentes

- `feature-dev:code-reviewer`: revisión independiente y de solo lectura de `lib/` (ciclo de vida, `BuildContext`, fugas, doble envío, consultas sin límite). Devolvió 8 hallazgos.
  - Se confirmaron 6 y se descartó 1 tras leer el esquema (H-15).
  - El de la renovación del token es real, pero se rebajó a BAJO.
- Una segunda revisión independiente del diff final, recogida en [AUDIT_360.md](AUDIT_360.md).

## Herramientas instaladas

| Herramienta | Versión | Cómo | Para qué |
|---|---|---|---|
| Grafana k6 | winget `GrafanaLabs.k6` | usuario, fuera del proyecto | Carga, pico, estrés y concurrencia |
| OSV-Scanner | winget `Google.OSVScanner` | usuario, fuera del proyecto | Vulnerabilidades conocidas en `pubspec.lock`: 0 en 127 paquetes |
| Supabase CLI | 3.5.0 (ya estaba) | npx | Advisors, consultas de solo lectura en producción y pila local |

**No instaladas:**
- Locust: k6 cubre los escenarios sin duplicar.
- pgbench: la carga real pasa por PostgREST y RLS, y pgbench se los saltaría.
- Semgrep, Trivy, CodeQL y Gitleaks: el repositorio no tiene contenedores propios. Los secretos se buscaron en el código y en todo el historial de Git con expresiones regulares (ver [SECURITY.md](SECURITY.md)).
- MiroFish: ver [MIROFISH.md](MIROFISH.md).

Ninguna de estas herramientas es dependencia de la app: ni `pubspec.yaml` ni las Edge Functions cambian.
