-- Ejecutar en el SQL Editor de un entorno de pruebas. Todo se revierte.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    partido uuid := gen_random_uuid();
    vuelta uuid := gen_random_uuid();
    v_cuota uuid := gen_random_uuid();
    usuarios uuid[] := '{}';
    jugador uuid;
    reserva uuid;
    siguiente uuid;
    pago uuid := gen_random_uuid();
begin
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Verificación','Equipo','Pista',current_date,current_date);
    for i in 1..15 loop
        jugador := gen_random_uuid();
        insert into auth.users(id,email,raw_user_meta_data)
            values(jugador,jugador::text || '@example.test','{"nombre_visible":"Prueba"}');
        insert into public.miembros(temporada_id,usuario_id,cargo)
            values(temporada,jugador,case when i=1 then 'responsable' else 'jugador' end);
        usuarios := array_append(usuarios,jugador);
    end loop;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria)
        values(partido,temporada,usuarios[1],'Final',current_date,'18:00','partido');
    begin
        perform public.cambiar_participacion(temporada,partido,true,usuarios[2]);
        raise exception 'Convocatoria sin voto';
    exception when raise_exception then
        if sqlerrm <> 'Solo puedes convocar a quien haya marcado Voy.' then raise; end if;
    end;
    for i in 1..15 loop
        perform set_config('request.jwt.claim.sub',usuarios[i]::text,true);
        perform public.cambiar_participacion(temporada,partido,true);
    end loop;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    for i in 1..14 loop
        perform public.cambiar_participacion(temporada,partido,true,usuarios[i]);
    end loop;
    begin
        perform public.cambiar_participacion(temporada,partido,true,usuarios[15]);
        raise exception 'Se admitió un jugador número 15';
    exception when raise_exception then
        if sqlerrm <> 'Ya hay 14 convocados.' then raise; end if;
    end;
    perform public.cambiar_participacion(temporada,partido,false,usuarios[2]);
    perform public.cambiar_participacion(temporada,partido,true,usuarios[15]);
    if (select count(*) from public.asistencias where actividad_id=partido and convocado) <> 14 then
        raise exception 'Recuento de convocatoria incorrecto';
    end if;

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',usuarios[2]::text,true);
    if (select count(*) from public.asistencias where actividad_id=partido) <> 1
       or exists(select 1 from public.asistencias where actividad_id=partido and usuario_id<>usuarios[2])
       or (select cardinality(public.lista_convocados(a)) from public.actividades a where id=partido) is distinct from 14 then
        raise exception 'Privacidad de la encuesta o visibilidad de la lista incorrecta';
    end if;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    if (select count(*) from public.asistencias where actividad_id=partido) <> 15 then
        raise exception 'El responsable no ve todas las respuestas';
    end if;
    reset role;

    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria)
        values(vuelta,temporada,usuarios[1],'Vuelta',current_date,'20:00','partido');
    update public.miembros set posicion='portero' where temporada_id=temporada and usuario_id=usuarios[3];
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',usuarios[3]::text,true);
    perform public.cambiar_participacion(temporada,vuelta,true);
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    perform public.cambiar_participacion(temporada,vuelta,true,usuarios[3]);
    perform public.alinear_partido(temporada,partido,usuarios[3],'cierre');
    if public.alinear_partido(temporada,vuelta,p_completar=>true) <> 1 then
        raise exception 'Completar debe cubrir la portería con el convocado';
    end if;
    begin
        perform public.alinear_partido(temporada,partido,usuarios[4],'cierre');
        raise exception 'Se permitió duplicar un puesto ocupado';
    exception when raise_exception then
        if sqlerrm <> 'Ese puesto ya está ocupado.' then raise; end if;
    end;
    perform public.alinear_partido(temporada,partido,usuarios[4],'cierre',usuarios[3]);
    perform set_config('request.jwt.claim.sub',usuarios[2]::text,true);
    if (select public.titulares_partido(a) from public.actividades a where id=partido)
           is distinct from jsonb_build_object(usuarios[4],'cierre')
       or (select public.titulares_partido(a) from public.actividades a where id=vuelta)
           is distinct from jsonb_build_object(usuarios[3],'portero') then
        raise exception 'Los cambios deben ser independientes por partido y visibles al equipo';
    end if;
    begin
        perform public.alinear_partido(temporada,vuelta,usuarios[3],null);
        raise exception 'Un lector pudo modificar la alineación';
    exception when insufficient_privilege then null;
    end;
    perform set_config('request.jwt.claim.sub',usuarios[3]::text,true);
    perform public.cambiar_participacion(temporada,vuelta,false);
    if (select public.titulares_partido(a) from public.actividades a where id=vuelta) <> '{}'::jsonb then
        raise exception 'El voto No voy debe liberar el puesto';
    end if;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    reset role;

    insert into public.cuotas(id,temporada_id,autor_id,concepto,fecha_limite)
        values(v_cuota,temporada,usuarios[1],'Prueba de reintento',date '2000-01-01');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos)
        select temporada,v_cuota,u,2000 from unnest(usuarios[1:3]) u;

    -- El flujo anterior marcaba el cargo aun cuando fallaba el proveedor.
    perform * from privado.recordatorios_vencidos();
    if exists(select 1 from privado.recordatorios_vencidos() where asunto='Cuota vencida: Prueba de reintento') then
        raise exception 'El flujo anterior no reprodujo la pérdida de reintento';
    end if;
    if (select count(*) from public.cargos_cuota where cuota_id=v_cuota and recordado_el is not null) <> 3 then
        raise exception 'No se reservaron los tres cargos de prueba';
    end if;
    update public.cargos_cuota set recordado_el=null where cuota_id=v_cuota;
    select r.reserva into strict reserva from public.reservar_recordatorios() r
        where r.cuota=v_cuota and r.usuario=usuarios[1];
    if exists(select 1 from public.reservar_recordatorios() r where r.cuota=v_cuota) then
        raise exception 'Se duplicó la reserva activa';
    end if;
    select reserva_aviso into siguiente from public.cargos_cuota where cuota_id=v_cuota and usuario_id=usuarios[2];
    perform public.finalizar_recordatorio(v_cuota,usuarios[2],siguiente,'aceptado');
    perform public.finalizar_recordatorio(v_cuota,usuarios[1],reserva,'rechazado');
    update public.cargos_cuota set reservado_el=now()-interval '15 minutes' where cuota_id=v_cuota and usuario_id=usuarios[1];
    select r.reserva into strict siguiente from public.reservar_recordatorios() r
        where r.cuota=v_cuota and r.usuario=usuarios[1];
    perform public.finalizar_recordatorio(v_cuota,usuarios[1],reserva,'aceptado');
    if exists(select 1 from public.cargos_cuota where cuota_id=v_cuota and usuario_id=usuarios[1] and recordado_el is not null) then
        raise exception 'Se confirmó una reserva antigua';
    end if;
    perform public.finalizar_recordatorio(v_cuota,usuarios[1],siguiente,'aceptado');
    if not exists(select 1 from public.cargos_cuota where cuota_id=v_cuota and usuario_id=usuarios[1] and recordado_el is not null) then
        raise exception 'El reintento aceptado debe confirmar el recordatorio';
    end if;
    update public.cargos_cuota set reservado_el=now()-interval '15 minutes' where cuota_id=v_cuota and usuario_id=usuarios[3];
    perform set_config('request.jwt.claim.sub',usuarios[3]::text,true);
    perform * from public.iniciar_pago_tarjeta(temporada,pago,v_cuota,2000);
    perform public.confirmar_pago_tarjeta(pago,'cs_test_' || pago::text,2000);
    if exists(select 1 from public.reservar_recordatorios() r where r.cuota=v_cuota) then
        raise exception 'Envío a un cargo pagado o ya recordado';
    end if;
end $$;
rollback;
