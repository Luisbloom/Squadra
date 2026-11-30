begin;

alter policy leer_asistencias on public.asistencias using (
    usuario_id = (select auth.uid()) or privado.mi_rol(temporada_id) in ('propietario','editor')
);

-- La lista del partido es visible al equipo. La encuesta se lee bajo RLS.
create function privado.lista_convocados(p_temporada uuid, p_actividad uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
    select array(select a.usuario_id from public.asistencias a
        where a.temporada_id=p_temporada and a.actividad_id=p_actividad and a.convocado
          and privado.mi_rol(p_temporada) is not null order by a.usuario_id)
$$;
create function public.lista_convocados(public.actividades)
returns uuid[] language sql stable security invoker set search_path = '' as $$
    select privado.lista_convocados($1.temporada_id, $1.id)
$$;
revoke all on function privado.lista_convocados(uuid,uuid), public.lista_convocados(public.actividades) from public, anon;
grant execute on function privado.lista_convocados(uuid,uuid), public.lista_convocados(public.actividades) to authenticated;

create or replace function privado.cambiar_participacion(p_temporada uuid, p_actividad uuid, p_valor boolean, p_convocado uuid default null)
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
            on conflict (actividad_id,usuario_id) do update set asiste=excluded.asiste, convocado=public.asistencias.convocado and excluded.asiste;
    else
        perform privado.exigir_escritura(p_temporada);
        if categoria_actual <> 'partido' then raise exception 'Solo se convoca para partidos.'; end if;
        if p_valor and not exists (
            select 1 from public.asistencias
            where actividad_id=p_actividad and usuario_id=p_convocado and asiste is true
        ) then raise exception 'Solo puedes convocar a quien haya marcado Voy.'; end if;
        if p_valor and (select count(*) from public.asistencias where actividad_id=p_actividad and convocado and usuario_id<>p_convocado) >= 14 then
            raise exception 'Ya hay 14 convocados.';
        end if;
        insert into public.asistencias(temporada_id,actividad_id,usuario_id,convocado)
            values (p_temporada,p_actividad,p_convocado,p_valor)
            on conflict (actividad_id,usuario_id) do update set convocado=excluded.convocado;
    end if;
    update public.temporadas set revision_agenda=revision_agenda+1 where id=p_temporada;
end $$;
commit;
