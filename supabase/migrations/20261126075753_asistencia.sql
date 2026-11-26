alter table public.actividades add unique (temporada_id,id);
create table public.asistencias (
    temporada_id uuid not null,
    actividad_id uuid not null,
    usuario_id uuid not null,
    asiste boolean,
    convocado boolean not null default false,
    primary key (actividad_id,usuario_id),
    foreign key (temporada_id,actividad_id) references public.actividades(temporada_id,id) on delete cascade,
    foreign key (temporada_id,usuario_id) references public.miembros(temporada_id,usuario_id) on delete cascade
);
create index asistencias_por_miembro on public.asistencias(temporada_id,usuario_id);
alter table public.asistencias enable row level security;
create policy leer_asistencias on public.asistencias for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
revoke all on public.asistencias from public,anon,authenticated;
grant select on public.asistencias to authenticated;

-- Bloquear primero la temporada, en el mismo orden que editar y archivar.
create function privado.cambiar_participacion(p_temporada uuid, p_actividad uuid, p_valor boolean, p_convocado uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
    categoria_actual text;
    archivada timestamptz;
begin
    if auth.uid() is null or privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    select archivada_el into archivada from public.temporadas where id = p_temporada for update;
    if archivada is not null then raise exception 'La temporada está archivada.'; end if;
    select categoria into categoria_actual from public.actividades where temporada_id=p_temporada and id=p_actividad;
    if categoria_actual is null then raise exception 'La actividad ya no existe.'; end if;
    if p_valor is null then raise exception 'Indica tu elección.'; end if;
    if p_convocado is null then
        if categoria_actual not in ('entrenamiento','partido') then raise exception 'La actividad no admite asistencia.'; end if;
        insert into public.asistencias(temporada_id,actividad_id,usuario_id,asiste)
            values (p_temporada,p_actividad,auth.uid(),p_valor)
            on conflict (actividad_id,usuario_id) do update set asiste=excluded.asiste;
    else
        perform privado.exigir_escritura(p_temporada);
        if categoria_actual <> 'partido' then raise exception 'Solo se convoca para partidos.'; end if;
        if p_valor and (select count(*) from public.asistencias where actividad_id=p_actividad and convocado and usuario_id<>p_convocado) >= 14 then
            raise exception 'Ya hay 14 convocados.';
        end if;
        insert into public.asistencias(temporada_id,actividad_id,usuario_id,convocado)
            values (p_temporada,p_actividad,p_convocado,p_valor)
            on conflict (actividad_id,usuario_id) do update set convocado=excluded.convocado;
    end if;
    update public.temporadas set revision_agenda=revision_agenda+1 where id=p_temporada;
end $$;

create function public.cambiar_participacion(p_temporada uuid, p_actividad uuid, p_valor boolean, p_convocado uuid default null)
returns void language sql security invoker set search_path = '' as $$
    select privado.cambiar_participacion(p_temporada,p_actividad,p_valor,p_convocado)
$$;
revoke all on function privado.cambiar_participacion(uuid,uuid,boolean,uuid), public.cambiar_participacion(uuid,uuid,boolean,uuid) from public,anon,authenticated;
grant execute on function privado.cambiar_participacion(uuid,uuid,boolean,uuid), public.cambiar_participacion(uuid,uuid,boolean,uuid) to authenticated;

create function privado.ajustar_asistencias() returns trigger language plpgsql security definer set search_path = '' as $$
begin
    if new.categoria not in ('entrenamiento','partido') then
        delete from public.asistencias where actividad_id=new.id;
    elsif new.categoria='entrenamiento' then
        update public.asistencias set convocado=false where actividad_id=new.id and convocado;
    end if;
    return new;
end $$;
revoke all on function privado.ajustar_asistencias() from public,anon,authenticated;
create trigger ajustar_asistencias after update of categoria on public.actividades
    for each row when (old.categoria is distinct from new.categoria) execute function privado.ajustar_asistencias();
