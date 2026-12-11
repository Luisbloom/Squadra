# Auditoría 360 de Squadra — 2026-12-03

**Proyecto:** Flutter 3.47 (web y APK) + Supabase (Postgres, RLS, Auth, Storage, Realtime, pg_cron y 6 Edge Functions en Deno en el momento de la auditoría; hoy son 10) + Stripe en modo prueba + Resend + Firebase Cloud Messaging + Cloudflare Pages.

- Rama: `auditoria-360`, que parte de `continuacion-squadra` en 5166604.
- Durante la auditoría en producción solo se hicieron lecturas. Después, **con autorización del autor del proyecto**, se desplegaron las 3 migraciones, `pagar-con-tarjeta` y la web, comprobando antes y después la visibilidad de cada usuario real ([PENDING.md](PENDING.md)).

## Resumen

- **23 hallazgos registrados** (21 en la auditoría y 2 más el 09/12): 3 ALTO, 7 MEDIO, 6 BAJO, 3 informativos y 4 descartados (falsos positivos o preexistentes). **Ningún crítico.** Detalle en [FINDINGS.md](FINDINGS.md).
- **Seguridad:**
  - no se encontró ninguna fuga entre equipos: RLS en todas las tablas, verificado con tráfico real;
  - ningún secreto en el código ni en el historial;
  - 0 vulnerabilidades conocidas en las dependencias;
  - se corrigieron una vía de spam (H-03), una redirección abierta en el pago (H-08) y la falta de cabeceras contra el clickjacking (H-06).
- **Escalabilidad:**
  - las dos causas de lentitud estaban en la base de datos (H-05 y H-21);
  - con 1.000 usuarios simultáneos, el p95 pasó de **4,61 s a 60 ms**, con 10 veces más datos y 0 % de errores;
  - una consulta que cualquiera podía lanzar y que crecía con el tamaño de la base de datos pasó de 254 a 4,9 ms;
  - tras un «Voy», los conectados releen solo esa actividad y no la agenda entera (H-12).
- **Integridad:**
  - la convocatoria resiste a todo un equipo pulsando a la vez y con doble toque;
  - crear una temporada ya es idempotente (H-07);
  - al saturar, el sistema falla rápido (504) sin dejar escrituras a medias.
- **No se ha demostrado:**
  - la capacidad del plan alojado;
  - más de 1.000 usuarios simultáneos;
  - el comportamiento ante fallos reales de Stripe, Resend o FCM de extremo a extremo;
  - un recorrido visual completo (hecho después, el 10-11/12, con Playwright).
  Ver [PENDING.md](PENDING.md).

## Método

1. **Inventario y estado inicial:** [TEST_RESULTS.md](TEST_RESULTS.md).
2. **Producción en solo lectura:** advisors, RLS, permisos, buckets y funciones `SECURITY DEFINER` ([SECURITY.md](SECURITY.md)).
3. **Código:** Edge Functions, migraciones y Flutter, con una revisión independiente por agente.
4. **Carga progresiva con k6** en la pila local (1 → 1.000 usuarios simultáneos), estrés y clasificación de errores ([LOAD_TESTS.md](LOAD_TESTS.md)).
5. **Diagnóstico:** `pg_stat_statements`, coste de cada columna y volumen de datos de 1k a 10k usuarios.
6. **Correcciones**, cada una con su prueba, y medición antes y después con los mismos datos ([PERFORMANCE.md](PERFORMANCE.md)).
7. **Revisión independiente del diff final** y corrección de lo que encontró.

## Matriz de cobertura

| Módulo / área | Revisado | Probado | Hallazgos |
|---|---|---|---|
| Cuenta (acceso, perfil, foto, cierre) | Código y RLS de perfiles y Storage | Tests de widgets | H-10 |
| Temporadas (crear, editar, archivar, menú) | Código y RPC | Widgets, SQL y carga | H-07, H-03, H-12 |
| Equipo (plantilla, invitaciones, cargos, pista) | Código, RPC y RLS | Widgets, carga y equivalencia de RLS | H-03, H-14 |
| Agenda (actividades, asistencia, convocatoria, espera, acta, MVP) | Código, RPC, RLS y columnas calculadas | Widgets, SQL, carga y concurrencia | H-05, H-12, H-21 |
| Calendario `.ics` | Edge Function y token | Deno, SQL y 404 en producción | — |
| Avisos push (web y Android) | Edge Function, cola, cron y lista cerrada de destinos | Deno, SQL y 401 en producción | H-09, H-01 |
| Tesorería (gastos, cuotas, pagos, caja, saldos) | Código, RPC y RLS | Widgets, SQL, carga (caja) y equivalencia de RLS | H-11 |
| Pago con tarjeta (Stripe) | Checkout, webhook, firmas e idempotencia | Node con Stripe simulado y SQL del recibo | H-08 |
| Correo (Resend) | Envío, idempotencia, plantilla y escapado | Node con Resend simulado | H-03 (residual) |
| Documentos (Storage) | Políticas, bucket y tipos | Widgets y equivalencia de RLS (fichas) | H-11 |
| Carta y póster | Código | Widgets | H-10 |
| Web publicada | Cabeceras | `curl -I` | H-06 |
| Dependencias y secretos | `pub outdated`, OSV y búsqueda en el historial | — | — |
| Interfaz visual y accesibilidad | **No** en esta pasada; después, 28 recorridos de Playwright (10-11/12) | Tests de widgets con `Semantics` ya existentes | — |

## Documentos

- [FINDINGS.md](FINDINGS.md): hallazgos con causa, evidencia y estado.
- [CHANGES.md](CHANGES.md): qué se cambió y por qué.
- [PENDING.md](PENDING.md): lo que se desplegó, lo que se hizo en los paneles y las pruebas que no se ejecutaron.
- [SECURITY.md](SECURITY.md), [TEST_RESULTS.md](TEST_RESULTS.md), [LOAD_TESTS.md](LOAD_TESTS.md), [CONCURRENCY.md](CONCURRENCY.md), [PERFORMANCE.md](PERFORMANCE.md), [SCALABILITY.md](SCALABILITY.md), [COST_ANALYSIS.md](COST_ANALYSIS.md), [MONITORING.md](MONITORING.md), [SKILLS.md](SKILLS.md) y [MIROFISH.md](MIROFISH.md).

Esto no garantiza que el proyecto esté libre de errores o vulnerabilidades. Es lo que se ha podido comprobar con las pruebas descritas.

## Estado al 11/12/2026

- **Hallazgos:** todos los ALTO, MEDIO y BAJO están corregidos y publicados. H-01 también se corrigió (09/12). Siguen aceptados H-17 (índices aún sin uso) y H-20 (las cuatro columnas calculadas de la agenda sin `search_path`, a propósito por rendimiento); H-02 sigue descartado porque exige el plan Pro.
- **Después de la auditoría:**
  - pruebas de intrusión contra la demo local (09/12): 64 llamadas de una cuenta ajena y de un jugador, todas rechazadas;
  - escaneo 360 de seguridad (10/12): inyección en el `.ics`, tope de correos de 30 al día por cuenta y 60 en total, y contraseña mínima de 8;
  - 58 ataques de inyección SQL, todos frenados;
  - verificación en dos pasos para toda la app y para el panel de administración;
  - CSP completa en la web, probada sin violaciones;
  - 28 recorridos de navegador con Playwright en escritorio y móvil.
- **Pruebas actuales:** `flutter analyze` sin avisos, 154 pruebas de Flutter (2 omitidas), 15 de Deno, las de Node, 21 archivos SQL y los dos recorridos reales en la demo local.
- **Edge Functions:** 10 (las 6 de la auditoría más `eliminar-cuenta`, `recibo`, `segundo-paso` y `admin`).
