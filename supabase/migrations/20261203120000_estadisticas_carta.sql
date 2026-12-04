-- Lo que muestra la carta de cada miembro: partidos con acta en los que fue
-- convocado, goles, asistencias, veces MVP y si fue MVP del último partido cerrado.
begin;

create function privado.estadisticas_carta(p_temporada uuid)
returns table (usuario_id uuid, partidos integer, goles integer, asistencias integer, mvps integer, mvp_ultimo boolean)
language sql stable security definer set search_path = '' as $$
    with jugados as (
        select a.actividad_id, a.voto_hasta, p.fecha, p.hora_inicio
        from public.actas a join public.actividades p on p.id = a.actividad_id
        where a.temporada_id = p_temporada and privado.mi_rol(p_temporada) is not null
    ), cerrados as (
        select * from jugados where voto_hasta <= now()
    ), ganadores as (
        select c.actividad_id, unnest(privado.mvp_partido(p_temporada, c.actividad_id)) as usuario_id
        from cerrados c
    ), ultimo as (
        select actividad_id from cerrados order by fecha desc, hora_inicio desc, actividad_id limit 1
    )
    select m.usuario_id,
        (select count(*) from public.asistencias s join jugados j using (actividad_id)
            where s.usuario_id = m.usuario_id and s.convocado)::integer,
        coalesce((select sum(e.goles) from public.estadisticas_partido e
            where e.temporada_id = p_temporada and e.usuario_id = m.usuario_id), 0)::integer,
        coalesce((select sum(e.asistencias) from public.estadisticas_partido e
            where e.temporada_id = p_temporada and e.usuario_id = m.usuario_id), 0)::integer,
        (select count(*) from ganadores g where g.usuario_id = m.usuario_id)::integer,
        exists (select 1 from ganadores g join ultimo u using (actividad_id) where g.usuario_id = m.usuario_id)
    from public.miembros m
    where m.temporada_id = p_temporada and privado.mi_rol(p_temporada) is not null
$$;

create function public.estadisticas_carta(p_temporada uuid)
returns table (usuario_id uuid, partidos integer, goles integer, asistencias integer, mvps integer, mvp_ultimo boolean)
language sql stable security invoker set search_path = '' as $$
    select * from privado.estadisticas_carta(p_temporada)
$$;

revoke all on function privado.estadisticas_carta(uuid), public.estadisticas_carta(uuid) from public, anon, authenticated;
grant execute on function privado.estadisticas_carta(uuid), public.estadisticas_carta(uuid) to authenticated;
commit;
