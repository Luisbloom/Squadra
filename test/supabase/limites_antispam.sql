-- Ejecutar en un entorno de pruebas. Todo se revierte.
-- Límites contra el abuso del envío de invitaciones (auditoría H-03).
begin;
do $$
declare
    ana uuid := gen_random_uuid();
    leo uuid := gen_random_uuid();
    fija uuid := gen_random_uuid();
    temporada uuid;
    i int;
    fallo text;
begin
    insert into auth.users(id,email,raw_user_meta_data) values
        (ana,ana::text || '@example.test','{"nombre_visible":"Ana"}'),
        (leo,leo::text || '@example.test','{"nombre_visible":"Leo"}');
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',ana::text,true);

    -- Reintentar con el mismo id (respuesta perdida) no crea otra temporada.
    temporada := public.crear_temporada('T1','Equipo','Pista',current_date,current_date+30,null,fija);
    if public.crear_temporada('T1','Equipo','Pista',current_date,current_date+30,null,fija) <> fija
        or (select count(*) from public.miembros where usuario_id=ana) <> 1 then
        raise exception 'el reintento con el mismo id debía devolver la misma temporada';
    end if;
    for i in 2..5 loop
        temporada := public.crear_temporada('T' || i,'Equipo','Pista',current_date,current_date+30,null);
    end loop;
    begin
        perform public.crear_temporada('T6','Equipo','Pista',current_date,current_date+30,null);
        raise exception 'debía rechazar la sexta temporada del día';
    exception when sqlstate '54000' then null;
    end;

    -- Otra cuenta no puede «reintentar» la temporada de Ana.
    perform set_config('request.jwt.claim.sub',leo::text,true);
    begin
        perform public.crear_temporada('X','Equipo','Pista',current_date,current_date+30,null,fija);
        raise exception 'debía rechazar un id ajeno';
    exception when unique_violation then null;
    end;
    perform set_config('request.jwt.claim.sub',ana::text,true);

    for i in 1..40 loop
        perform public.crear_invitacion(temporada,'jugador' || i || '@example.test','jugador',gen_random_uuid()::text);
    end loop;
    -- Repetir la misma invitación (mismo código) no cuenta como nueva.
    begin
        perform public.crear_invitacion(temporada,'otro@example.test','jugador',gen_random_uuid()::text);
        raise exception 'debía rechazar la invitación 41 del día';
    exception when sqlstate '54000' then
        get stacked diagnostics fallo = message_text;
        if fallo not like 'Has enviado demasiadas invitaciones%' then raise exception 'mensaje: %', fallo; end if;
    end;
end $$;
rollback;
