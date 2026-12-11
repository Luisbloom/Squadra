# Rendimiento: antes y después

Todo está medido en la pila local de [LOAD_TESTS.md](LOAD_TESTS.md), con los mismos scripts, la misma semilla y los mismos parámetros.

## Consultas sueltas (`\timing`, como jugador, sin carga)

| Consulta | 1k usuarios, antes | 10k usuarios, antes | 10k usuarios, después |
|---|---|---|---|
| Mis temporadas | 2,2 ms | 3,4 ms | 2,4 ms |
| Agenda de 60 actividades con columnas calculadas | 55 ms (36 ms tras H-05) | 39,7 ms (con H-05) | **32,2 ms** |
| `actividades` sin filtro de temporada (la que puede pedir cualquiera) | 29 ms | **254 ms** | **4,9 ms** |
| Huella RLS: 80 usuarios × 15 tablas | — | 145 s | **4,3 s** |

## Bajo carga

| Escenario | Antes | Después | Cambio |
|---|---|---|---|
| 500 usuarios, p95 de lectura | 71 ms | 44 ms | −38 % |
| 1.000 usuarios, p95 de lectura | 4,61 s | 669 ms (H-05) → **60 ms** (H-05 + H-21, con 10 veces más datos) | −98 % |
| 1.000 usuarios, p99 de lectura | 7,64 s | **85 ms** | −98 % |
| 1.000 usuarios, errores inesperados | 0,26 % | **0 %** | |
| 1.000 usuarios, peticiones por segundo atendidas | 188 | **290** | +54 % |
| Estrés sin pausas, errores | 15,2 % | 6,7 % (H-05) | −56 % |

El tiempo de base de datos de la consulta de la agenda, medido con `pg_stat_statements` durante el estrés, fue de 92 ms de media. Antes de optimizar sumaba el 99,9 % del tiempo total.

## Por qué mejoró

1. **H-05:** cada fila de la agenda calculaba 4 columnas con 8 cambios de `search_path`. Quitar el `SET` de los 4 envoltorios `SECURITY INVOKER` lo reduce a la mitad y deja a Postgres integrarlos en la consulta.
2. **H-21:** las políticas RLS llamaban a `privado.mi_rol()` en cada fila. Ahora el conjunto de temporadas del usuario se calcula una vez por consulta y se compara por hash.
3. Las consultas más cortas liberan antes la conexión. El pool de PostgREST, de 10 conexiones, era el cuello de botella al saturar (504 `PGRST003`), así que caben más peticiones por segundo.

Ninguna optimización toca la seguridad: la visibilidad por usuario es idéntica (prueba de equivalencia) y los accesos indebidos siguen en 0.

## Sin optimizar todavía

- **H-12, corregido después en la app:** cada «Voy» hacía que todos los conectados a esa temporada recargaran la agenda entera, de unos 8,4 KB por petición. Ahora releen solo la actividad que cambió. El escenario de k6 no reproducía estas recargas (cada usuario lee una vez por sesión), así que las cifras de arriba no cambian. El menú, que bajaba la agenda entera para calcular el próximo partido, pide desde el 04/12 solo las actividades de hoy en adelante.
- La agenda sigue calculando 4 columnas por fila con funciones `SECURITY DEFINER`. Juntarlas en una sola columna cambiaría el contrato con la app.
