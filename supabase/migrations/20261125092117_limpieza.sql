-- Limpieza: funciones que ya no usa nada, pg_net fuera del esquema public
-- (aviso de seguridad de Supabase) e índices para dos claves foráneas.

-- Pagos entre compañeros: ya no existen (todo pasa por el equipo).
drop function if exists public.registrar_pago(uuid, uuid, uuid, uuid, bigint, text);
drop function if exists privado.registrar_pago(uuid, uuid, uuid, uuid, bigint, text);
drop function if exists privado.saldo_efectivo(uuid, uuid);
-- Sustituida por resumen_caja, que también cuenta las salidas.
drop function if exists public.estado_caja(uuid);
drop function if exists privado.estado_caja(uuid);

-- pg_net no se puede mover de esquema: se reinstala en «extensions». Sus
-- funciones siguen en «net», que es lo que usa el recordatorio diario.
drop extension if exists pg_net;
create extension if not exists pg_net with schema extensions;

create index if not exists cargos_por_cuota on public.cargos_cuota (temporada_id, cuota_id);
create index if not exists repartos_por_gasto on public.repartos (temporada_id, gasto_id);
