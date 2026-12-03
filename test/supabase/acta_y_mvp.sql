-- Ejecutar en el SQL Editor de un entorno de pruebas. Todo se revierte.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    jugado uuid := gen_random_uuid();
    futuro uuid := gen_random_uuid();
    u uuid[] := '{}';
    jugador uuid;
begin
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Acta','Equipo','Pista',current_date-3,current_date+3);
    for i in 1..4 loop
        jugador := gen_random_uuid();
        insert into auth.users(id,email,raw_user_meta_data)
            values(jugador,jugador::text || '@example.test','{"nombre_visible":"Prueba"}');
        insert into public.miembros(temporada_id,usuario_id,cargo)
            values(temporada,jugador,case when i=1 then 'responsable' else 'jugador' end);
        u := array_append(u,jugador);
    end loop;
    perform set_config('request.jwt.claim.sub',u[1]::text,true);
    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria) values
        (jugado,temporada,u[1],'Ida',current_date-1,'18:00','partido'),
        (futuro,temporada,u[1],'Vuelta',current_date+1,'18:00','partido');
    for i in 1..3 loop
        perform set_config('request.jwt.claim.sub',u[i]::text,true);
        perform public.cambiar_participacion(temporada,jugado,true);
    end loop;

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',u[2]::text,true);
    begin
        perform public.guardar_acta(temporada,jugado,1,0);
        raise exception 'Un jugador pudo guardar el acta';
    exception when insufficient_privilege then null;
    end;

    perform set_config('request.jwt.claim.sub',u[1]::text,true);
    begin
        perform public.guardar_acta(temporada,futuro,1,0);
        raise exception 'Se admitió el acta de un partido sin empezar';
    exception when raise_exception then
        if sqlerrm <> 'El acta se rellena cuando empieza el partido.' then raise; end if;
    end;
    begin
        perform public.guardar_acta(temporada,jugado,1,0,
            jsonb_build_array(jsonb_build_object('usuario',u[4],'goles',1)));
        raise exception 'Se admitieron estadísticas de un no convocado';
    exception when raise_exception then
        if sqlerrm <> 'Solo los convocados tienen estadísticas.' then raise; end if;
    end;
    begin
        perform public.guardar_acta(temporada,jugado,1,0,
            jsonb_build_array(jsonb_build_object('usuario',u[2],'goles',2)));
        raise exception 'Se admitieron más goles que el resultado';
    exception when raise_exception then
        if sqlerrm <> 'Hay más goles o asistencias que goles a favor.' then raise; end if;
    end;
    begin
        perform public.guardar_acta(temporada,jugado,1,0,
            jsonb_build_array(jsonb_build_object('usuario',u[2],'goles',-1)));
        raise exception 'Se admitieron goles negativos';
    exception when raise_exception then
        if sqlerrm <> 'Estadísticas no válidas.' then raise; end if;
    end;
    if exists(select 1 from public.actas where actividad_id=jugado) then
        raise exception 'Un acta rechazada dejó datos a medias';
    end if;

    perform public.guardar_acta(temporada,jugado,3,1, jsonb_build_array(
        jsonb_build_object('usuario',u[2],'goles',2,'asistencias',1),
        jsonb_build_object('usuario',u[3],'goles',1)));
    -- Corrección: el segundo gol del 2 fue del 3.
    perform public.guardar_acta(temporada,jugado,3,1, jsonb_build_array(
        jsonb_build_object('usuario',u[2],'goles',1,'asistencias',1),
        jsonb_build_object('usuario',u[3],'goles',2)));
    perform set_config('request.jwt.claim.sub',u[4]::text,true);
    if (select public.acta_partido(a) from public.actividades a where id=jugado)
        is distinct from jsonb_build_object('goles_favor',3,'goles_contra',1,
            'voto_hasta',(select voto_hasta from public.actas where actividad_id=jugado),
            'estadisticas',jsonb_build_object(
                u[2],jsonb_build_object('goles',1,'asistencias',1),
                u[3],jsonb_build_object('goles',2,'asistencias',0))) then
        raise exception 'El acta corregida no es la esperada o no la ve el equipo';
    end if;

    perform set_config('request.jwt.claim.sub',u[3]::text,true);
    begin
        perform public.cambiar_participacion(temporada,jugado,false);
        raise exception 'Se cambió la convocatoria de un partido con acta';
    exception when raise_exception then
        if sqlerrm <> 'El partido ya tiene acta: la convocatoria no se puede cambiar.' then raise; end if;
    end;
    reset role;
    begin
        update public.actividades set fecha=current_date+2 where id=jugado;
        raise exception 'Se movió un partido con acta';
    exception when raise_exception then
        if sqlerrm <> 'El partido ya tiene acta: no se puede cambiar su tipo ni su horario.' then raise; end if;
    end;

    update public.actas set voto_hasta=now()-interval '1 second' where actividad_id=jugado;
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',u[1]::text,true);
    begin
        perform public.guardar_acta(temporada,jugado,4,1);
        raise exception 'Se corrigió un acta cerrada';
    exception when raise_exception then
        if sqlerrm <> 'El acta ya está cerrada.' then raise; end if;
    end;
    reset role;
end $$;
rollback;
