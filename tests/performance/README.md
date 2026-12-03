# Pruebas de rendimiento y concurrencia

**Solo contra el Supabase local** (`scripts/demo-local.ps1`, en `.dart_tool/demo-local`). Los scripts de k6 se niegan a usar otra URL, y los SQL piden `-v local=1`.

Hace falta [k6](https://grafana.com/docs/k6/latest/set-up/install-k6/) y Docker con la pila local arrancada.

```bash
P="docker exec -i supabase_db_squadra-demo-local psql -U postgres -v ON_ERROR_STOP=1 -v local=1 -q"

# Datos: 1.000 usuarios en equipos de 16, con 60 actividades por equipo (≈7 s)
$P -v usuarios=1000 -v por_equipo=16 -v actividades=60 < tests/performance/semilla.sql

# Carga: nivel (humo|carga|pico|aguante|estres), usuarios virtuales, [usuarios de la semilla], [por equipo]
./tests/performance/correr.sh humo 1
./tests/performance/correr.sh carga 500
DURACION=15m ./tests/performance/correr.sh aguante 300
DEPURAR=1 ./tests/performance/correr.sh carga 50     # imprime cada respuesta de error

# Concurrencia: equipo, tamaño del equipo, partidos
./tests/performance/concurrencia.sh 1 16 5

# Borrar SOLO los datos de carga
$P < tests/performance/limpiar.sql
```

Los resúmenes se guardan en `resultados/<nivel>-<usuarios>.json`.

Umbrales:
- errores inesperados por debajo del 1 %;
- p95 de lectura por debajo de 500 ms y p95 de escritura por debajo de 800 ms;
- ningún acceso indebido.

Un `403` del perfil intruso es un rechazo correcto y no cuenta como error.

Para cambios de políticas RLS, compara la salida de `equivalencia_rls.sql` antes y después de aplicar la migración: debe ser idéntica.

Resultados e interpretación: [`docs/audit-360/LOAD_TESTS.md`](../../docs/audit-360/LOAD_TESTS.md).
