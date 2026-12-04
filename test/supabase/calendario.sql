-- Ejecutar en el SQL Editor de un entorno de pruebas. Todo se revierte.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    partido uuid := gen_random_uuid();
    ana uuid := gen_random_uuid();
    leo uuid := gen_random_uuid();
    primero text;
    segundo text;
    agenda jsonb;
begin
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Liga','Sala Sur','Pista',current_date,current_date+30);
    insert into auth.users(id,email,raw_user_meta_data) values
        (ana,ana::text || '@example.test','{"nombre_visible":"Ana"}'),
        (leo,leo::text || '@example.test','{"nombre_visible":"Leo"}');
    insert into public.miembros(temporada_id,usuario_id,cargo) values
        (temporada,ana,'responsable'),(temporada,leo,'jugador');
    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria,pabellon)
        values(partido,temporada,ana,'Final',current_date+2,'18:00','partido','Pabellón Norte');

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',leo::text,true);
    perform public.cambiar_participacion(temporada,partido,true);
    primero := public.enlace_calendario(temporada);
    if length(primero) <> 64 or public.enlace_calendario(temporada) <> primero then
        raise exception 'El enlace debe ser largo y estable';
    end if;
    begin
        perform public.agenda_por_token(primero);
        raise exception 'Un usuario pudo leer la agenda por token';
    exception when insufficient_privilege then null;
    end;
    segundo := public.enlace_calendario(temporada, true);
    if segundo = primero then raise exception 'Renovar debe cambiar el enlace'; end if;
    perform set_config('request.jwt.claim.sub',gen_random_uuid()::text,true);
    begin
        perform public.enlace_calendario(temporada);
        raise exception 'Alguien ajeno obtuvo un enlace';
    exception when insufficient_privilege then null;
    end;
    reset role;

    set local role service_role;
    if public.agenda_por_token(primero) is not null then
        raise exception 'El enlace anterior sigue valiendo';
    end if;
    agenda := public.agenda_por_token(segundo);
    if agenda->>'equipo' <> 'Sala Sur'
       or agenda->'actividades'->0->>'titulo' <> 'Final'
       or (agenda->'actividades'->0->>'convocado')::boolean is not true
       or agenda->'actividades'->0->>'inicio' <> '18:00:00' then
        raise exception 'Agenda por token incorrecta: %', agenda;
    end if;
    if public.agenda_por_token('inventado') is not null then
        raise exception 'Un token inventado devolvió datos';
    end if;
    reset role;

    delete from public.miembros where temporada_id=temporada and usuario_id=leo;
    set local role service_role;
    if public.agenda_por_token(segundo) is not null then
        raise exception 'El enlace debe anularse al salir de la temporada';
    end if;
    reset role;
end $$;
rollback;
