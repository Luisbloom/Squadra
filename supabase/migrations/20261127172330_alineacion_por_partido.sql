begin;
alter table public.asistencias add column puesto text
    check (puesto is null or (puesto in ('portero','cierre','ala','pivot') and convocado));
-- Antes se mostraba a los convocados en su puesto de temporada.
update public.asistencias a set puesto=m.puesto from public.miembros m
where a.temporada_id=m.temporada_id and a.usuario_id=m.usuario_id and a.convocado
    and m.cargo <> 'entrenador' and m.puesto is not null;

create function privado.liberar_puesto_partido() returns trigger language plpgsql set search_path='' as $$
begin
    new.puesto := null;
    return new;
end $$;
create trigger liberar_puesto before update of convocado on public.asistencias for each row
    when (not new.convocado) execute function privado.liberar_puesto_partido();

create function privado.titulares_partido(t uuid, partido uuid) returns jsonb
language sql stable security definer set search_path='' as $$
    select coalesce(jsonb_object_agg(usuario_id, puesto), '{}'::jsonb)
    from public.asistencias where temporada_id=t and actividad_id=partido and convocado
        and puesto is not null and privado.mi_rol(t) is not null
$$;
create function public.titulares_partido(public.actividades) returns jsonb
language sql stable set search_path='' as $$ select privado.titulares_partido($1.temporada_id,$1.id) $$;

create function privado.alinear_partido(p_temporada uuid,p_partido uuid,p_jugador uuid,p_puesto text,p_por uuid,p_completar boolean)
returns integer language plpgsql security definer set search_path='' as $$
declare
    origen text;
    plaza text;
    cantidad integer;
    puestos_liberados integer;
    total integer := 0;
begin
    perform privado.exigir_escritura(p_temporada);
    if not exists(select 1 from public.actividades where temporada_id=p_temporada and id=p_partido and categoria='partido')
        then raise exception 'El partido ya no está disponible.'; end if;
    if p_puesto is not null and p_puesto not in ('portero','cierre','ala','pivot') then
        raise exception 'Elige portero, cierre, ala o pívot.';
    end if;
    -- Un cambio de cargo puede haber dejado a un entrenador ocupando una plaza.
    update public.asistencias a set puesto=null from public.miembros m
    where a.actividad_id=p_partido and a.puesto is not null and
        m.temporada_id=a.temporada_id and m.usuario_id=a.usuario_id and m.cargo='entrenador';
    get diagnostics puestos_liberados = row_count;
    if p_completar then
        foreach plaza in array array['portero','cierre','ala','pivot'] loop
            select greatest(0,privado.plazas_puesto(plaza)-count(*)) into cantidad
                from public.asistencias where actividad_id=p_partido and puesto=plaza;
            update public.asistencias a set puesto=plaza where a.actividad_id=p_partido and a.usuario_id in (
                select s.usuario_id from public.asistencias s join public.miembros m using(temporada_id,usuario_id)
                where s.actividad_id=p_partido and s.convocado and s.puesto is null
                  and m.posicion=plaza and m.cargo<>'entrenador' order by m.incorporado_el,s.usuario_id limit cantidad
            );
            get diagnostics cantidad = row_count;
            total := total + cantidad;
        end loop;
    else
        select a.puesto into origen from public.asistencias a join public.miembros m using(temporada_id,usuario_id)
            where a.actividad_id=p_partido and a.usuario_id=p_jugador and a.convocado and m.cargo<>'entrenador';
        if not found then raise exception 'El jugador ya no está disponible para este partido.'; end if;
        if p_por is not null then
            if p_por=p_jugador then return 0; end if;
            update public.asistencias set puesto=origen where actividad_id=p_partido and usuario_id=p_por
                and convocado and puesto=p_puesto;
            if not found then raise exception 'Ese jugador ya no está en ese puesto.'; end if;
        end if;
        if p_puesto is not null and (select count(*) from public.asistencias where actividad_id=p_partido
            and puesto=p_puesto and usuario_id<>p_jugador) >= privado.plazas_puesto(p_puesto)
            then raise exception 'Ese puesto ya está ocupado.'; end if;
        update public.asistencias set puesto=p_puesto where actividad_id=p_partido and usuario_id=p_jugador;
        total := 1;
    end if;
    if total>0 or puestos_liberados>0 then
        update public.temporadas set revision_agenda=revision_agenda+1 where id=p_temporada;
    end if;
    return total;
end $$;
create function public.alinear_partido(p_temporada uuid,p_partido uuid,p_jugador uuid default null,
    p_puesto text default null,p_por uuid default null,p_completar boolean default false)
returns integer language sql set search_path='' as $$
    select privado.alinear_partido(p_temporada,p_partido,p_jugador,p_puesto,p_por,p_completar)
$$;
revoke all on function privado.liberar_puesto_partido(), privado.titulares_partido(uuid,uuid), public.titulares_partido(public.actividades),
    privado.alinear_partido(uuid,uuid,uuid,text,uuid,boolean),public.alinear_partido(uuid,uuid,uuid,text,uuid,boolean) from public,anon,authenticated;
grant execute on function privado.titulares_partido(uuid,uuid), public.titulares_partido(public.actividades),
    privado.alinear_partido(uuid,uuid,uuid,text,uuid,boolean),public.alinear_partido(uuid,uuid,uuid,text,uuid,boolean) to authenticated;
commit;
