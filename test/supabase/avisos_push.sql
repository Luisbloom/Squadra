-- Ejecutar en el SQL Editor de un entorno de pruebas. Todo se revierte.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    partido uuid := gen_random_uuid();
    usuarios uuid[] := '{}';
    jugador uuid;
    clave text := repeat('B', 87);
    secreto text := repeat('a', 22);
    item record;
begin
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Avisos','Equipo','Pista',current_date,current_date+30);
    for i in 1..16 loop
        jugador := gen_random_uuid();
        insert into auth.users(id,email,raw_user_meta_data)
            values(jugador,jugador::text || '@example.test','{"nombre_visible":"Prueba"}');
        insert into public.miembros(temporada_id,usuario_id,cargo)
            values(temporada,jugador,case when i=1 then 'responsable' else 'jugador' end);
        usuarios := array_append(usuarios,jugador);
    end loop;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria,pabellon)
        values(partido,temporada,usuarios[1],'Final',current_date+1,'18:00','partido','Norte');

    set local role authenticated;
    -- Activar: se valida el servicio y las claves; repetir no duplica.
    perform set_config('request.jwt.claim.sub',usuarios[16]::text,true);
    begin
        perform public.activar_push('https://evil.example/x',clave,secreto);
        raise exception 'Se aceptó un servicio de avisos ajeno';
    exception when raise_exception then
        if sqlerrm <> 'Este navegador usa un servicio de avisos no admitido.' then raise; end if;
    end;
    begin
        perform public.activar_push('https://fcm.googleapis.com/fcm/send/x','corta',secreto);
        raise exception 'Se aceptó una clave rota';
    exception when raise_exception then
        if sqlerrm <> 'Suscripción de avisos no válida.' then raise; end if;
    end;
    perform public.activar_push('https://fcm.googleapis.com/fcm/send/dieciseis',clave,secreto);
    perform public.activar_push('https://fcm.googleapis.com/fcm/send/dieciseis',clave,secreto);
    if not public.push_activo('https://fcm.googleapis.com/fcm/send/dieciseis') then
        raise exception 'El dispositivo debe quedar activo';
    end if;
    perform set_config('request.jwt.claim.sub',usuarios[15]::text,true);
    perform public.activar_push('https://fcm.googleapis.com/fcm/send/quince',clave,secreto);
    if public.push_activo('https://fcm.googleapis.com/fcm/send/dieciseis') then
        raise exception 'Se ve el dispositivo de otro';
    end if;
    begin
        perform public.reservar_push();
        raise exception 'Un usuario pudo leer la cola';
    exception when insufficient_privilege then null;
    end;

    -- Se apuntan 16: entran 14; el 15 y el 16 esperan. Apuntarse uno mismo no avisa.
    for i in 1..16 loop
        perform set_config('request.jwt.claim.sub',usuarios[i]::text,true);
        perform public.cambiar_participacion(temporada,partido,true);
    end loop;
    reset role;
    if (select count(*) from privado.cola_push) <> 0 then
        raise exception 'Nadie debe recibir aviso por su propio Voy: %', (select array_agg(titulo) from privado.cola_push);
    end if;

    -- Una baja promociona al 15 (aviso de convocado) y el 16 pasa a primero (aviso de espera).
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',usuarios[5]::text,true);
    perform public.cambiar_participacion(temporada,partido,false);
    reset role;
    if (select array_agg(c.titulo order by d.endpoint) from privado.cola_push c join privado.dispositivos_push d on d.id=c.dispositivo_id)
       <> array['Eres el 1.º en la lista de espera','Estás convocado: Final'] then
        raise exception 'Avisos de la promoción incorrectos: %', (select array_agg(titulo) from privado.cola_push);
    end if;
    -- Seguir siendo el primero no repite el aviso.
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    perform public.mover_en_espera(temporada,partido,usuarios[16],true);
    reset role;
    if (select count(*) from privado.cola_push) <> 2 then raise exception 'Aviso de espera repetido'; end if;

    -- La víspera avisa una sola vez a cada convocado con avisos activos.
    perform privado.avisar_visperas();
    perform privado.avisar_visperas();
    if (select count(*) from privado.cola_push where titulo='Mañana: Final') <> 1
       or (select cuerpo from privado.cola_push where titulo='Mañana: Final') <> 'A las 18:00 en Norte.' then
        raise exception 'Víspera incorrecta';
    end if;

    -- Entrega: 201 borra el aviso, 500 lo reintenta más tarde y 410 borra el dispositivo.
    set local role service_role;
    for item in select * from public.reservar_push() loop
        perform public.finalizar_push(item.id, item.reserva,
            case when item.titulo like 'Eres%' then 500
                 when item.titulo like 'Mañana%' then 410 else 201 end);
    end loop;
    if exists (select 1 from public.reservar_push()) then raise exception 'Nada debe estar disponible aún'; end if;
    reset role;
    if (select count(*) from privado.cola_push) <> 1
       or (select intentos from privado.cola_push) <> 1
       or (select disponible_el from privado.cola_push) <= now()
       or exists (select 1 from privado.dispositivos_push where usuario_id=usuarios[15]) then
        raise exception 'Resultado de la entrega incorrecto';
    end if;

    -- Android (FCM): el token se guarda con prefijo y recibe la misma cola.
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',usuarios[2]::text,true);
    begin
        perform public.activar_push_android('corto');
        raise exception 'Se aceptó un token roto';
    exception when raise_exception then
        if sqlerrm <> 'Suscripción de avisos no válida.' then raise; end if;
    end;
    perform public.activar_push_android('dGVzdA:APA91b' || repeat('x', 140));
    if not public.push_activo('fcm:dGVzdA:APA91b' || repeat('x', 140)) then
        raise exception 'El móvil debe quedar activo';
    end if;
    reset role;
    perform privado.avisar(usuarios[2], 'Hola', 'Desde el móvil', '/');
    if (select count(*) from privado.cola_push c join privado.dispositivos_push d on d.id = c.dispositivo_id
        where d.endpoint like 'fcm:%') <> 1 then
        raise exception 'El móvil debe recibir el aviso';
    end if;
    delete from privado.dispositivos_push where usuario_id = usuarios[2];

    -- Desactivar borra el dispositivo y su cola.
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',usuarios[16]::text,true);
    perform public.desactivar_push('https://fcm.googleapis.com/fcm/send/dieciseis');
    reset role;
    if exists (select 1 from privado.cola_push) or exists (select 1 from privado.dispositivos_push) then
        raise exception 'Desactivar debe borrarlo todo';
    end if;
end $$;
rollback;
