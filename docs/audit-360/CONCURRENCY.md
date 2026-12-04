# Concurrencia e integridad

## Convocatoria: todo el equipo pulsa «Voy» a la vez

Script: `tests/performance/concurrencia.js` (lanzado con `concurrencia.sh <equipo> 16 5`).

**Montaje:**
- 16 miembros de un mismo equipo y 5 partidos nuevos con 14 plazas cada uno.
- Por cada partido, los 16 usuarios virtuales empiezan a la vez y cada uno manda **dos peticiones idénticas en paralelo** (doble toque).
- En total son 32 escrituras simultáneas por partido y 160 en toda la prueba.
- Después se lee el estado final en la base de datos con la cuenta del responsable.

| Comprobación (por partido) | Base de 1.000 usuarios | Base de 10.000 usuarios |
|---|---|---|
| Las dos pulsaciones responden 2xx | ✓ | ✓ |
| Una sola fila por jugador (sin duplicados) | ✓ | ✓ |
| Los 16 constan con «Voy» | ✓ | ✓ |
| Como mucho 14 convocados | ✓ | ✓ |
| Exactamente 14 convocados (plazas llenas) | ✓ | ✓ |
| Nadie convocado y en espera a la vez | ✓ | ✓ |
| Lista de espera sin huecos ni repetidos | ✓ | ✓ |
| Convocados + en espera = 16 | ✓ | ✓ |

115 de 115 comprobaciones pasaron, con 0 errores HTTP.

**Por qué funciona:**
- `cambiar_participacion` bloquea la temporada (`select … for update`), lo que pone en fila las escrituras de un mismo equipo.
- `asistencias` tiene clave primaria `(actividad_id, usuario_id)` y se escribe con `on conflict do update`.
- El precio es que dos equipos distintos nunca se bloquean entre sí, pero dentro de un equipo las escrituras van de una en una. Con 16–25 personas por equipo es asumible: en las cargas, el p95 de escritura fue de 6–10 ms.

**Limitación de la prueba:** demuestra que el resultado es correcto, pero no se ha comprobado que la prueba fallaría si se quitara el bloqueo.

## Otras garantías comprobadas

| Escenario | Cómo se comprueba | Resultado |
|---|---|---|
| Crear temporada: reintento tras perder la respuesta | `test/supabase/limites_antispam.sql` | Mismo id = misma temporada; un id ajeno da `23505` |
| Límite de invitaciones con peticiones simultáneas | Cerrojo consultivo y el `for update` previo de `exigir_escritura` (confirmado por el revisor) | No se puede pasar de 40 |
| Webhook de Stripe repetido o fuera de orden | `test/correo/stripe_webhook.test.mjs` y `test/supabase/recibo_tarjeta.sql` (ya existían) | Un solo abono y un solo recibo |
| Dos peticiones de pago de la misma cuota | `test/correo/checkout.test.mjs` | Misma operación de Stripe (`Idempotency-Key`) |
| Doble envío en formularios de la app | Revisor independiente | Protegidos con `_ocupado`/`_guardando` e ids de cliente. El único que faltaba era `crear_temporada` (H-07) |
| Saturación | Estrés: 504 del pool antes de ejecutar | Sin escrituras a medias |

## Integridad tras las pruebas masivas

- `limpiar.sql` deja la base de datos local igual que antes: 18 usuarios y 13 temporadas, que eran los valores iniciales, y 0 filas huérfanas en `avisos_enviados`.
- La demo no se tocó, salvo 3 fichas temporales de la prueba de equivalencia, que se borraron después.
