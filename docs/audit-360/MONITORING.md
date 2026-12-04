# Monitorización y prevención de regresiones

Squadra no usa ninguna plataforma de monitorización de pago y esta auditoría no añade ninguna. Todo lo de abajo es gratuito y ya está disponible.

## Qué mirar y dónde

| Señal | Dónde | Umbral para actuar |
|---|---|---|
| Consultas lentas | `supabase inspect db outliers --remote` y `... calls --remote` | Alguna consulta con media de más de 50 ms o que sume más del 50 % del tiempo |
| Avisos de seguridad y rendimiento | `supabase db advisors --remote --level info` | Cualquier aviso `ERROR`, o un `WARN` nuevo que no esté en FINDINGS como aceptado |
| Conexiones y bloqueos | `supabase inspect db locks / blocking / long-running-queries --remote` | Bloqueos de más de 5 s, o transacciones abiertas de más de 1 min |
| Crecimiento de tablas | `supabase inspect db table-stats --remote` | Base de datos por encima de 400 MB (el plan gratuito tiene 500 MB) |
| Cola de avisos push | `select count(*), max(intentos) from privado.cola_push;` | Más de 500 pendientes, o filas con 5 o más intentos: el envío está fallando |
| Recibos con tarjeta sin enviar | `select count(*) from public.pagos where metodo='tarjeta' and estado='confirmado' and ...` (ver `reservar_recibos_tarjeta`) | Alguno pendiente durante más de 1 h |
| Cron | `select jobname, status, start_time from cron.job_run_details order by start_time desc limit 20;` | Cualquier estado `failed` |
| Edge Functions | Panel de Supabase, *Edge Functions → Logs*. Ya escriben `console.error` con el código de Stripe, Resend o FCM, sin datos personales ni claves | Errores 5xx repetidos |
| Consumo del plan | Panel de Supabase, *Usage* (egress, MAU, Realtime, invocaciones) | Por encima del 70 % de cualquier cuota a mitad de mes |
| Resend | Panel de Resend, *Emails* | Rebotes o quejas; más de 80 envíos en un día (tope de 100 en el plan gratuito) |

`supabase inspect` y `db advisors` solo leen. `db query --remote --read-only` no puede cambiar nada.

## Pruebas rápidas de regresión de rendimiento

Contra la pila local, nunca contra producción. Los scripts se niegan a usar otra URL.

```bash
# 1. Datos sintéticos (≈7 s para 1.000 usuarios, ≈15 s para 10.000)
docker exec -i supabase_db_squadra-demo-local psql -U postgres -v ON_ERROR_STOP=1 -v local=1 -q \
  -v usuarios=1000 -v por_equipo=16 -v actividades=60 < tests/performance/semilla.sql
# 2. Humo (30 s) y carga de referencia (≈3 min)
./tests/performance/correr.sh humo 1
./tests/performance/correr.sh carga 500
# 3. Concurrencia de la convocatoria
./tests/performance/concurrencia.sh 1 16 5
# 4. Limpieza (solo datos @carga.squadra.test)
docker exec -i supabase_db_squadra-demo-local psql -U postgres -v ON_ERROR_STOP=1 -v local=1 -q < tests/performance/limpiar.sql
```

Los umbrales de k6 están en el propio script: errores inesperados por debajo del 1 %, p95 de lectura por debajo de 500 ms, p95 de escritura por debajo de 800 ms y `acceso_indebido == 0`. Si alguno falla, k6 termina con un código distinto de cero.

Referencia de este PC, que hay que volver a medir tras cambios en la BD: con 500 usuarios, **p95 de lectura 44 ms**, **p95 de escritura 6 ms** y 0 % de errores.

**Qué ejecutar cuándo:**
- La prueba de humo y la de concurrencia son baratas y pueden ir en cada cambio de migraciones.
- La carga de 1.000 usuarios, el estrés y el aguante se lanzan a mano: tardan minutos y ocupan toda la CPU.

Si se cambian políticas RLS, hay que repetir la comprobación de equivalencia:

```bash
P="docker exec -i supabase_db_squadra-demo-local psql -U postgres -v ON_ERROR_STOP=1 -q -tA"
$P < tests/performance/equivalencia_rls.sql > antes.txt
# … aplicar la migración …
$P < tests/performance/equivalencia_rls.sql > despues.txt && diff antes.txt despues.txt
```

## Salud del servicio

- `GET https://<proyecto>.supabase.co/functions/v1/calendario` (sin token) debe responder 404.
- `POST .../functions/v1/push` sin el secreto debe responder 401.

Si cualquiera devuelve otra cosa, la función no está desplegada o está rota. No añaden carga y no necesitan credenciales.
