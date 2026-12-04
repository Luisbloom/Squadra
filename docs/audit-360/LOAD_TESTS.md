# Pruebas de carga

## Entorno

**Todo se ejecutó contra el Supabase local, nunca contra producción.**

| | |
|---|---|
| Máquina | Un solo PC: AMD Ryzen 7 7435HS (16 hilos) y 24 GB de RAM |
| Servidor | Docker Desktop con 16 CPU y 11,5 GB |
| Supabase local | CLI 3.5.0, con PostgREST y su pool de **10 conexiones** |
| Generador de carga | Grafana k6, **en la misma máquina** |

Esto tiene una consecuencia: el generador y el servidor compiten por la CPU, así que **los límites medidos son los de este PC, no los de Supabase alojado**.

Scripts en [`tests/performance/`](../../tests/performance/):
- `escenario.js`: perfiles de [MIROFISH.md](MIROFISH.md) y 5 niveles (`humo`, `carga`, `pico`, `aguante` y `estres`).
- `concurrencia.js`.
- `semilla.sql` y `limpiar.sql`.
- `equivalencia_rls.sql`.

Cada usuario virtual se identifica con un JWT firmado con el secreto local; no hay inicios de sesión reales. Las peticiones son las mismas que hace la app:

| Petición | Equivale a |
|---|---|
| `temporadas` con `miembros!inner` | `servicio_temporadas.dart` |
| `actividades` con las 6 columnas calculadas y `asistencias` | `servicio_agenda.dart` |
| `miembros` con `perfiles!inner` | `servicio_equipo.dart` |
| RPC `cambiar_participacion`, `estadisticas_carta`, `resumen_caja` y `guardar_actividad` | Las mismas llamadas de la app |

**Datos:** `semilla.sql`, siempre con ids deterministas.
- **Base:** 1.000 usuarios, 63 equipos de 16 y 60 actividades por equipo, que dan 3.830 actividades y 38.995 asistencias.
- **Volumen:** 10.000 usuarios, 625 equipos, 37.519 actividades y 359.619 asistencias (106 MB de BD).

**Usuarios simultáneos y peticiones por segundo no son lo mismo.** Cada usuario virtual hace pausas humanas de 1 a 15 s, así que 1.000 usuarios equivalen a unas 290 peticiones por segundo. El nivel `estres` no hace pausas.

## Resultados

En las ejecuciones marcadas con ¹, el 4 % de «fallos» eran los `403` legítimos del intruso. Después se marcaron como respuesta esperada y dejaron de contar.

| Ejecución | Datos | Petic./s | Errores inesperados | p95 lectura | p99 lectura | p95 escritura | Accesos indebidos |
|---|---|---|---|---|---|---|---|
| Humo, 1 usuario | 1k | 0,3 | 0 % | 68 ms | 69 ms | 9 ms | 0 |
| Carga, 50 ¹ | 1k | 15,5 | 0 % | 66 ms | 69 ms | 10 ms | 0 |
| Carga, 100 ¹ | 1k | 30,1 | 0 % | 65 ms | 70 ms | 10 ms | 0 |
| Carga, 250 ¹ | 1k | 73,3 | 0 % | 62 ms | 67 ms | 9 ms | 0 |
| Carga, 500 ¹ (antes) | 1k | 147,7 | 0 % | 71 ms | 84 ms | 9 ms | 0 |
| Carga, 1.000 (antes) | 1k | 187,6 | **0,26 %** | **4,61 s** | **7,64 s** | **4,66 s** | 0 |
| Estrés sin pausas (antes) | 1k | 245,1 | **15,2 %** | 11,6 s | 12,4 s | 11,4 s | 0 |
| Carga, 500 (tras H-05) | 1k | 148,4 | 0 % | 44 ms | 50 ms | 6 ms | 0 |
| Carga, 1.000 (tras H-05) | 1k | 285,8 | 0 % | 669 ms | 1,73 s | 573 ms | 0 |
| Estrés sin pausas (tras H-05) | 1k | 272,8 | 6,7 % | 12,0 s | 13,5 s | 11,6 s | 0 |
| **Carga, 1.000 (tras H-05 + H-21)** | **10k** | **290,5** | **0 %** | **60 ms** | **85 ms** | **10 ms** | **0** |

Los resúmenes de k6 están en `tests/performance/resultados/*.json` y `*.txt`.

### Qué falla al saturar

Se clasificaron los errores del estrés tras H-05 (`resultados/estres-errores.txt`): **todos los inesperados son `504 PGRST003`, «Timed out acquiring connection from pool»**.
- PostgREST rechaza la petición antes de tocar la base de datos, así que no hubo escrituras a medias.
- No hubo ningún `500` ni ningún error de integridad.
- Las únicas otras respuestas de error fueron `403` legítimos.

### Niveles no ejecutados

- El pico de 2.500 y los niveles de 2.500, 5.000 y 10.000 no se ejecutaron. Con 1.000 ya había degradación grave antes de optimizar, y en este PC el generador y el servidor comparten CPU (en el estrés la CPU total llegó al 90–97 %). Se interrumpió una ejecución de pico y su resultado parcial se borró.
- El aguante largo tampoco: solo hay ejecuciones de 3 a 4 minutos.

### Aguante corto y recuperación

- En una ejecución de 40 s con 30 usuarios (`aguante-30.json`) no hubo errores.
- **Recuperación tras el estrés:** a los 15 s de terminar, la CPU de la BD bajó del 520 % al 0,3 %, PostgREST volvió a 11 conexiones inactivas y la siguiente ejecución empezó con 0 % de errores. No quedó ninguna conexión colgada.
