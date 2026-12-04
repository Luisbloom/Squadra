-- Datos sintéticos para las pruebas de carga. SOLO en el Supabase local.
-- Uso: psql -v local=1 -v usuarios=1000 -v por_equipo=16 -v actividades=60 -f semilla.sql
-- Todo lo creado lleva el dominio @carga.squadra.test o el prefijo «Carga »;
-- limpiar.sql borra exactamente eso. Ids deterministas (md5) = reproducible.
\set ON_ERROR_STOP on
-- Solo en la pila local: hay que pedirlo expresamente con -v local=1.
\if :{?local}
\else
\echo 'Rechazado: estos datos son solo para el Supabase local. Añade -v local=1.'
\quit
\endif
select set_config('squadra.usuarios', :'usuarios', false),
       set_config('squadra.por_equipo', :'por_equipo', false),
       set_config('squadra.actividades', :'actividades', false);

do $$
declare
    n int := current_setting('squadra.usuarios')::int;
    por int := current_setting('squadra.por_equipo')::int;
    acts int := current_setting('squadra.actividades')::int;
    equipos int := ceil(n::numeric / por);
    temporada uuid; duenyo uuid; act uuid; i int; e int; a int;
begin
    if exists (select 1 from auth.users where email like '%@carga.squadra.test') then
        raise exception 'Ya hay datos de carga: ejecuta limpiar.sql antes.';
    end if;
    perform setseed(0.42);
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    select '00000000-0000-0000-0000-000000000000', md5('carga-' || g)::uuid, 'authenticated',
        'authenticated', 'carga-' || g || '@carga.squadra.test', '', now(),
        '{"provider":"email","providers":["email"]}', jsonb_build_object('nombre_visible', 'Jugador ' || g),
        now(), now()
    from generate_series(1, n) g;

    for e in 0 .. equipos - 1 loop
        duenyo := md5('carga-' || (e * por + 1))::uuid;
        perform set_config('request.jwt.claims', json_build_object('sub', duenyo, 'role', 'authenticated')::text, true);
        temporada := public.crear_temporada('Carga ' || e, 'Equipo carga ' || e, 'Pabellón ' || e,
            date '2026-09-01', date '2027-06-30', null);
        insert into public.miembros (temporada_id, usuario_id, cargo)
        select temporada, md5('carga-' || g)::uuid, 'jugador'
        from generate_series(e * por + 2, least((e + 1) * por, n)) g;
        for a in 1 .. acts loop
            act := public.guardar_actividad(temporada, gen_random_uuid(), false,
                case when a % 3 = 0 then 'Partido ' || a else 'Entreno ' || a end,
                date '2026-09-01' + a * 4, time '20:00', time '21:30',
                case when a % 3 = 0 then 'partido' else 'entrenamiento' end,
                'Pabellón ' || e, null, null, null, null);
            -- Respuestas ya dadas (sin pasar por la convocatoria automática).
            insert into public.asistencias (temporada_id, actividad_id, usuario_id, asiste)
            select temporada, act, m.usuario_id, random() < .7
            from public.miembros m where m.temporada_id = temporada and random() < .6;
        end loop;
    end loop;
    raise notice 'Creados % usuarios en % equipos con % actividades cada uno.', n, equipos, acts;
end $$;
analyze auth.users, public.perfiles, public.temporadas, public.miembros, public.actividades, public.asistencias;
