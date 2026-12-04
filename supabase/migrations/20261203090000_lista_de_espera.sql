-- Convocatoria con lista de espera: quien marca Voy en un partido entra si queda
-- plaza (14) y, si no, espera su turno. Una baja hace entrar al primero de la lista.
-- Responsables y editores pueden reordenar la lista y convocar directamente.
begin;

alter table public.asistencias add column espera integer,
    add constraint espera_solo_apuntados check (espera is null or (asiste is true and not convocado));

-- Llamar con la temporada ya bloqueada: así dos peticiones nunca ven la misma plaza libre.
create function privado.rellenar_convocatoria(p_actividad uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
    libres integer;
begin
    select 14 - count(*) into libres from public.asistencias where actividad_id=p_actividad and convocado;
    if libres <= 0 then return; end if;
    update public.asistencias set convocado=true, espera=null
    where actividad_id=p_actividad and usuario_id in (
        select usuario_id from public.asistencias
        where actividad_id=p_actividad and espera is not null
        order by espera, usuario_id limit libres
    );
end $$;

create function privado.poner_en_espera(p_actividad uuid, p_usuario uuid) returns void
language sql security definer set search_path = '' as $$
    update public.asistencias a set espera=(
        select coalesce(max(espera),0)+1 from public.asistencias where actividad_id=p_actividad
    )
    where a.actividad_id=p_actividad and a.usuario_id=p_usuario and a.asiste is true
      and not a.convocado and a.espera is null
      and not exists (select 1 from public.miembros m
          where m.temporada_id=a.temporada_id and m.usuario_id=a.usuario_id and m.cargo='entrenador')
$$;

drop function public.cambiar_participacion(uuid,uuid,boolean,uuid);
drop function privado.cambiar_participacion(uuid,uuid,boolean,uuid);

create function privado.cambiar_participacion(p_temporada uuid, p_actividad uuid, p_valor boolean,
    p_convocado uuid default null, p_sustituye uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
    categoria_actual text;
    archivada timestamptz;
    previa boolean;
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
        select asiste into previa from public.asistencias where actividad_id=p_actividad and usuario_id=auth.uid();
        insert into public.asistencias(temporada_id,actividad_id,usuario_id,asiste)
            values (p_temporada,p_actividad,auth.uid(),p_valor)
            on conflict (actividad_id,usuario_id) do update set asiste=excluded.asiste,
                convocado=public.asistencias.convocado and excluded.asiste,
                espera=case when excluded.asiste then public.asistencias.espera end;
        if categoria_actual='partido' then
            -- Repetir Voy no devuelve a la lista a quien el cuerpo técnico sacó.
            if p_valor and previa is distinct from true then
                perform privado.poner_en_espera(p_actividad, auth.uid());
            end if;
            perform privado.rellenar_convocatoria(p_actividad);
        end if;
    else
        perform privado.exigir_escritura(p_temporada);
        if categoria_actual <> 'partido' then raise exception 'Solo se convoca para partidos.'; end if;
        if p_valor then
            if not exists (
                select 1 from public.asistencias
                where actividad_id=p_actividad and usuario_id=p_convocado and asiste is true
            ) then raise exception 'Solo puedes convocar a quien haya marcado Voy.'; end if;
            -- Quien sale por decisión del cuerpo técnico no vuelve solo a la lista de espera.
            if p_sustituye is not null and p_sustituye <> p_convocado then
                update public.asistencias set convocado=false
                    where actividad_id=p_actividad and usuario_id=p_sustituye and convocado;
                if not found then raise exception 'Ese jugador ya no está convocado.'; end if;
            end if;
            if (select count(*) from public.asistencias where actividad_id=p_actividad and convocado and usuario_id<>p_convocado) >= 14 then
                raise exception 'Ya hay 14 convocados.';
            end if;
            update public.asistencias set convocado=true, espera=null
                where actividad_id=p_actividad and usuario_id=p_convocado;
        else
            update public.asistencias set convocado=false, espera=null
                where actividad_id=p_actividad and usuario_id=p_convocado;
            perform privado.rellenar_convocatoria(p_actividad);
        end if;
    end if;
    update public.temporadas set revision_agenda=revision_agenda+1 where id=p_temporada;
end $$;

create function public.cambiar_participacion(p_temporada uuid, p_actividad uuid, p_valor boolean,
    p_convocado uuid default null, p_sustituye uuid default null)
returns void language sql security invoker set search_path = '' as $$
    select privado.cambiar_participacion(p_temporada,p_actividad,p_valor,p_convocado,p_sustituye)
$$;

create function privado.mover_en_espera(p_temporada uuid, p_actividad uuid, p_jugador uuid, p_subir boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
    mio integer;
    vecino uuid;
    suyo integer;
begin
    perform privado.exigir_escritura(p_temporada);
    select espera into mio from public.asistencias
        where temporada_id=p_temporada and actividad_id=p_actividad and usuario_id=p_jugador;
    if mio is null then raise exception 'Ese jugador ya no está en la lista de espera.'; end if;
    select usuario_id, espera into vecino, suyo from public.asistencias
        where actividad_id=p_actividad and espera is not null and usuario_id<>p_jugador
          and (case when p_subir then espera <= mio else espera >= mio end)
        order by case when p_subir then -espera else espera end, usuario_id limit 1;
    if vecino is null then return; end if;
    -- Si comparten número (no debería), el desempate deja al que se mueve delante o detrás.
    if suyo = mio then suyo := suyo + case when p_subir then -1 else 1 end; end if;
    update public.asistencias set espera = case usuario_id when p_jugador then suyo else mio end
        where actividad_id=p_actividad and usuario_id in (p_jugador, vecino);
    update public.temporadas set revision_agenda=revision_agenda+1 where id=p_temporada;
end $$;

create function public.mover_en_espera(p_temporada uuid, p_actividad uuid, p_jugador uuid, p_subir boolean)
returns void language sql security invoker set search_path = '' as $$
    select privado.mover_en_espera(p_temporada,p_actividad,p_jugador,p_subir)
$$;

-- El orden de la lista es visible a todo el equipo, como la convocatoria.
create function privado.lista_espera(p_temporada uuid, p_actividad uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
    select array(select a.usuario_id from public.asistencias a
        where a.temporada_id=p_temporada and a.actividad_id=p_actividad and a.espera is not null
          and privado.mi_rol(p_temporada) is not null order by a.espera, a.usuario_id)
$$;
create function public.lista_espera(public.actividades)
returns uuid[] language sql stable security invoker set search_path = '' as $$
    select privado.lista_espera($1.temporada_id, $1.id)
$$;

-- Si sale un miembro de la temporada, su plaza pasa al primero de la lista.
create function privado.rellenar_tras_baja() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    perform privado.rellenar_convocatoria(old.actividad_id);
    return null;
end $$;
create trigger rellenar_tras_baja after delete on public.asistencias for each row
    when (old.convocado) execute function privado.rellenar_tras_baja();

create or replace function privado.ajustar_asistencias() returns trigger language plpgsql security definer set search_path = '' as $$
declare
    jugador uuid;
begin
    if new.categoria not in ('entrenamiento','partido') then
        delete from public.asistencias where actividad_id=new.id;
    elsif new.categoria='entrenamiento' then
        update public.asistencias set convocado=false, espera=null
            where actividad_id=new.id and (convocado or espera is not null);
    else
        for jugador in select usuario_id from public.asistencias
            where actividad_id=new.id and asiste is true order by usuario_id loop
            perform privado.poner_en_espera(new.id, jugador);
        end loop;
        perform privado.rellenar_convocatoria(new.id);
    end if;
    return new;
end $$;

-- Los partidos por jugar pasan a la nueva regla; los ya jugados conservan su convocatoria.
do $$
declare
    partido uuid;
begin
    for partido in select id from public.actividades where categoria='partido' and fecha >= current_date loop
        update public.asistencias a set espera=o.puesto from (
            select s.usuario_id, row_number() over (order by s.usuario_id) as puesto
            from public.asistencias s join public.miembros m using (temporada_id,usuario_id)
            where s.actividad_id=partido and s.asiste is true and not s.convocado and m.cargo<>'entrenador'
        ) o where a.actividad_id=partido and a.usuario_id=o.usuario_id;
        perform privado.rellenar_convocatoria(partido);
    end loop;
end $$;

revoke all on function privado.rellenar_convocatoria(uuid), privado.poner_en_espera(uuid,uuid),
    privado.rellenar_tras_baja(), privado.ajustar_asistencias(),
    privado.cambiar_participacion(uuid,uuid,boolean,uuid,uuid), public.cambiar_participacion(uuid,uuid,boolean,uuid,uuid),
    privado.mover_en_espera(uuid,uuid,uuid,boolean), public.mover_en_espera(uuid,uuid,uuid,boolean),
    privado.lista_espera(uuid,uuid), public.lista_espera(public.actividades)
    from public, anon, authenticated;
grant execute on function
    privado.cambiar_participacion(uuid,uuid,boolean,uuid,uuid), public.cambiar_participacion(uuid,uuid,boolean,uuid,uuid),
    privado.mover_en_espera(uuid,uuid,uuid,boolean), public.mover_en_espera(uuid,uuid,uuid,boolean),
    privado.lista_espera(uuid,uuid), public.lista_espera(public.actividades)
    to authenticated;
commit;
