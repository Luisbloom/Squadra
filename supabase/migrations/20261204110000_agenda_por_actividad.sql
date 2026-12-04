-- H-12: cada «Voy» hacía que todos los conectados releyeran la agenda entera.
-- Cada cambio de la agenda dice ahora qué actividad cambió (ultima_actividad);
-- los clientes releen solo esa. null = puede haber cambiado más (acta: también
-- las estadísticas), y entonces releen todo, como antes.

alter table public.temporadas add column ultima_actividad uuid;
grant select (ultima_actividad) on public.temporadas to authenticated;

CREATE OR REPLACE FUNCTION privado.cambiar_participacion(p_temporada uuid, p_actividad uuid, p_valor boolean, p_convocado uuid DEFAULT NULL::uuid, p_sustituye uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    update public.temporadas set revision_agenda=revision_agenda+1, ultima_actividad=p_actividad where id=p_temporada;
end $function$;

CREATE OR REPLACE FUNCTION privado.mover_en_espera(p_temporada uuid, p_actividad uuid, p_jugador uuid, p_subir boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    update public.temporadas set revision_agenda=revision_agenda+1, ultima_actividad=p_actividad where id=p_temporada;
end $function$;

CREATE OR REPLACE FUNCTION privado.alinear_partido(p_temporada uuid, p_partido uuid, p_jugador uuid, p_puesto text, p_por uuid, p_completar boolean)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
        update public.temporadas set revision_agenda=revision_agenda+1, ultima_actividad=p_partido where id=p_temporada;
    end if;
    return total;
end $function$;

CREATE OR REPLACE FUNCTION privado.guardar_acta(p_temporada uuid, p_partido uuid, p_goles_favor integer, p_goles_contra integer, p_estadisticas jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
    partido public.actividades%rowtype;
    cierre timestamptz;
    fila jsonb;
    jugador uuid;
    goles integer;
    asistencias integer;
    total_goles integer := 0;
    total_asistencias integer := 0;
begin
    perform privado.exigir_escritura(p_temporada);
    select * into partido from public.actividades where temporada_id=p_temporada and id=p_partido;
    if not found or partido.categoria <> 'partido' then
        raise exception 'El partido ya no está disponible.';
    end if;
    if (partido.fecha + partido.hora_inicio) at time zone 'Europe/Madrid' > now() then
        raise exception 'El acta se rellena cuando empieza el partido.';
    end if;
    if p_goles_favor is null or p_goles_contra is null
       or p_goles_favor not between 0 and 99 or p_goles_contra not between 0 and 99 then
        raise exception 'Indica un resultado entre 0 y 99.';
    end if;
    if jsonb_typeof(coalesce(p_estadisticas,'[]'::jsonb)) <> 'array' then
        raise exception 'Estadísticas no válidas.';
    end if;
    select voto_hasta into cierre from public.actas where actividad_id=p_partido;
    if cierre is not null and cierre <= now() then
        raise exception 'El acta ya está cerrada.';
    end if;

    insert into public.actas(actividad_id,temporada_id,goles_favor,goles_contra,voto_hasta)
        values (p_partido,p_temporada,p_goles_favor,p_goles_contra,now() + interval '24 hours')
        on conflict (actividad_id) do update
            set goles_favor=excluded.goles_favor, goles_contra=excluded.goles_contra;
    -- Con acta ya no entra nadie desde la lista de espera.
    update public.asistencias set espera=null where actividad_id=p_partido and espera is not null;
    delete from public.estadisticas_partido where actividad_id=p_partido;

    for fila in select * from jsonb_array_elements(coalesce(p_estadisticas,'[]'::jsonb)) loop
        begin
            jugador := (fila->>'usuario')::uuid;
            goles := coalesce((fila->>'goles')::integer, 0);
            asistencias := coalesce((fila->>'asistencias')::integer, 0);
        exception when others then
            raise exception 'Estadísticas no válidas.';
        end;
        if goles not between 0 and 99 or asistencias not between 0 and 99 then
            raise exception 'Estadísticas no válidas.';
        end if;
        if not exists (select 1 from public.asistencias
                       where actividad_id=p_partido and usuario_id=jugador and convocado) then
            raise exception 'Solo los convocados tienen estadísticas.';
        end if;
        if goles + asistencias > 0 then
            insert into public.estadisticas_partido(actividad_id,temporada_id,usuario_id,goles,asistencias)
                values (p_partido,p_temporada,jugador,goles,asistencias)
                on conflict (actividad_id,usuario_id) do update
                    set goles=excluded.goles, asistencias=excluded.asistencias;
        end if;
    end loop;

    select coalesce(sum(e.goles),0), coalesce(sum(e.asistencias),0)
        into total_goles, total_asistencias
        from public.estadisticas_partido e where e.actividad_id=p_partido;
    if total_goles > p_goles_favor or total_asistencias > p_goles_favor then
        raise exception 'Hay más goles o asistencias que goles a favor.';
    end if;
    update public.temporadas set revision_agenda=revision_agenda+1, ultima_actividad=null where id=p_temporada;
end $function$;

CREATE OR REPLACE FUNCTION privado.notificar_agenda()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
    update public.temporadas set revision_agenda = revision_agenda + 1,
        ultima_actividad = case when tg_op = 'DELETE' then old.id else new.id end
    where id = case when tg_op = 'DELETE' then old.temporada_id else new.temporada_id end;
    return null;
end;
$function$;
