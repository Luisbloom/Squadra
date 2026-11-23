-- Ejecutar con psql -v ON_ERROR_STOP=1 en una base local con las migraciones.
-- Los usuarios de prueba y sus actividades solo viven en esta transacción.
begin;

select set_config('qa.responsable', gen_random_uuid()::text, true),
       set_config('qa.capitan', gen_random_uuid()::text, true),
       set_config('qa.jugador', gen_random_uuid()::text, true),
       set_config('qa.actividad', gen_random_uuid()::text, true);

insert into auth.users(id, email, email_confirmed_at, raw_user_meta_data)
select id::uuid, id || '@example.test', now(), '{}'::jsonb
from unnest(array[current_setting('qa.responsable'), current_setting('qa.capitan'),
                  current_setting('qa.jugador')]) as cuentas(id);

set local role authenticated;
select set_config('request.jwt.claim.sub', current_setting('qa.responsable'), true);
select set_config('qa.temporada', public.crear_temporada(
    'Copa de invierno', 'Sala Centro', 'Toledo', '2026-11-01', '2026-11-30', null
)::text, true);
reset role;
insert into public.miembros (temporada_id, usuario_id, cargo)
values (current_setting('qa.temporada')::uuid, current_setting('qa.capitan')::uuid, 'capitan'),
       (current_setting('qa.temporada')::uuid, current_setting('qa.jugador')::uuid, 'jugador');

set local role authenticated;
do $$
declare
    temporada uuid := current_setting('qa.temporada')::uuid;
    actividad uuid := current_setting('qa.actividad')::uuid;
    otra uuid := gen_random_uuid();
begin
    perform set_config('request.jwt.claim.sub', current_setting('qa.capitan'), true);
    perform public.guardar_actividad(temporada, actividad, false, 'Entrenamiento', '2026-11-12',
        '18:30', '20:00', 'entrenamiento', 'Centro', null, '18:15', null, 'Petos');
    perform public.guardar_actividad(temporada, actividad, false, 'Entrenamiento', '2026-11-12',
        '18:30', '20:00', 'entrenamiento', 'Centro', null, '18:15', null, 'Petos');
    if (select count(*) from public.actividades where id = actividad) <> 1 then
        raise exception 'El reintento de creación debe conservar una sola actividad.';
    end if;
    perform public.guardar_actividad(temporada, actividad, true, 'Entrenamiento', '2026-11-12',
        '18:30', '20:00', 'entrenamiento', 'Norte', null, '18:15', null, 'Petos');
    perform set_config('request.jwt.claim.sub', current_setting('qa.jugador'), true);
    begin
        update public.actividades set pabellon = 'Sur' where id = actividad;
        raise exception 'La escritura directa del jugador se permitió.';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.eliminar_actividad(temporada, actividad);
        raise exception 'El jugador pudo eliminar la actividad por RPC.';
    exception when insufficient_privilege then null;
    end;
    if not exists (select from public.actividades where id = actividad and pabellon = 'Norte'
        and hora_convocatoria = '18:15' and autor_id = current_setting('qa.capitan')::uuid) then
        raise exception 'La actividad no conserva sus datos o la autoría.';
    end if;
    perform set_config('request.jwt.claim.sub', current_setting('qa.responsable'), true);
    begin
        perform public.editar_temporada(temporada, 'Copa', 'Sala Centro', 'Toledo', '2026-11-13', '2026-11-30', null);
        raise exception 'Se permitió recortar el intervalo de una actividad.';
    exception when raise_exception then
        if sqlerrm <> 'Hay actividades fuera de las nuevas fechas de la temporada.' then raise; end if;
    end;
    perform public.guardar_actividad(temporada, otra, false, 'Partido', '2026-11-20',
        '16:00', null, 'partido', null, null, null, null, null);
    perform set_config('request.jwt.claim.sub', current_setting('qa.capitan'), true);
    begin
        perform public.eliminar_actividad(temporada, otra);
        raise exception 'La capitana eliminó la actividad de otra cuenta.';
    exception when insufficient_privilege then null;
    end;
    perform set_config('request.jwt.claim.sub', current_setting('qa.responsable'), true);
    perform public.eliminar_actividad(temporada, actividad);
    if exists (select from public.actividades where id = actividad) then
        raise exception 'El responsable no pudo eliminar la actividad de la capitana.';
    end if;
end;
$$;
rollback;
