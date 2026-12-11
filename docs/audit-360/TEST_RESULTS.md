# Resultados de las pruebas

## Estado inicial (antes de tocar nada, rama `continuacion-squadra`, 5166604)

| Prueba | Resultado |
|---|---|
| `flutter analyze` | Sin avisos |
| `flutter test` | 129 superados, 2 omitidos |
| Deno (`supabase/functions/calendario`, `push`) | 7 superados |
| Node (`test/correo/*.test.mjs`, uno a uno) | 5 superados. Al lanzar la carpeta entera, Node falla al cargar; uno a uno van bien |
| SQL (`test/supabase/*.sql`, pila local) | 7 de 8. `demo.sql` falla por los datos de la demo local (H-18) |
| Supabase advisors (producción) | 6 `WARN` y 8 `INFO` (ver FINDINGS) |
| OSV-Scanner (`pubspec.lock`) | 0 vulnerabilidades en 127 paquetes |

## Estado final (rama `auditoria-360`)

| Prueba | Resultado | Cambio |
|---|---|---|
| `flutter analyze` | Sin avisos | = |
| `flutter test` | 129 superados, 2 omitidos | `mis_temporadas_test` comprueba ahora que se envía el id |
| Node `test/correo` | **6 superados** | +1: `vuelta()` de Stripe (H-08) |
| Deno | 7 superados | = (no se tocaron esas funciones) |
| SQL | **8 de 9** | +`limites_antispam.sql` (H-03 y H-07). `demo.sql` sigue fallando, igual que antes |
| Equivalencia de RLS (80 usuarios × 15 tablas) | Idéntica antes y después de H-21 | Nueva |
| Concurrencia de la convocatoria | 115 de 115 comprobaciones, en las bases de 1k y de 10k | Nueva |
| Carga de 1.000 usuarios con 10k registrados | Todos los umbrales de k6 cumplidos | Nueva (ver LOAD_TESTS) |
| Recargas por actividad (H-12) | Tests de widgets y del cliente Realtime simulado: cambio suelto, borrado, aviso duplicado y salto | Nueva |
| `recorrido_real_test` contra la **pila local** (Realtime real) | 2 de 2 superados. Los avisos llegan con la actividad cambiada. Una pasada falló por un tiempo de espera; al repetirla pasó, y se atribuyó al arranque en frío de Realtime, que ya era conocido | Nueva. No se lanzó contra producción, porque crea temporadas e invitaciones |

## Revisiones independientes

1. **Agente revisor sobre `lib/`:** 8 hallazgos. Se confirmaron 6 (2 corregidos y 4 pendientes), 1 se descartó (H-15) y 1 se rebajó y se corrigió (H-09).
2. **Agente revisor sobre el diff final:**
   - Confirma que las 15 políticas reescritas conceden las mismas filas, que `vuelta()` no tiene forma de saltarse y que los permisos y las carreras de `crear_temporada` e invitaciones son correctos.
   - Encontró 2 defectos que se corrigieron:
     - los mensajes de límite no estaban en los traductores de errores de Dart, y el usuario veía un error genérico;
     - `semilla.sql` y `limpiar.sql` no exigían confirmar que la base era local, y la limpieza podía dejar huérfanos. Ahora requieren `-v local=1` y borran todo lo que cuelga de los usuarios sintéticos.

## No ejecutado

Ver [PENDING.md](PENDING.md#pruebas-que-no-se-han-ejecutado).

## Estado al 11/12/2026

| Prueba | Resultado |
|---|---|
| `flutter analyze` | Sin avisos |
| `flutter test` | 154 superadas, 2 omitidas |
| Deno (6 archivos de `supabase/functions`) | 15 superadas |
| SQL (`test/supabase/*.sql`, 21 archivos) | Todos pasan en la demo regenerada, `demo.sql` incluido (H-18 resuelto al regenerar) |
| Recorridos reales (`scripts/demo-local.ps1 -Probar`) | 2 de 2 |
| Playwright (web publicada y local) | 28 recorridos en escritorio y móvil |
| Ataques de inyección SQL (`scripts/ataques_inyeccion.mjs`) | 58 de 58 frenados |
