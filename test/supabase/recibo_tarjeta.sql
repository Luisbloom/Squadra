-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    jugador uuid := gen_random_uuid();
    cuota uuid := gen_random_uuid();
    primero uuid := gen_random_uuid();
    segundo uuid := gen_random_uuid();
    reserva1 uuid;
    reserva2 uuid;
begin
    insert into auth.users(id,email,raw_user_meta_data)
        values(jugador,jugador::text || '@example.test','{"nombre_visible":"Prueba"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Verificación','Equipo','Pista',current_date,current_date);
    insert into public.miembros(temporada_id,usuario_id,cargo)
        values(temporada,jugador,'responsable');
    perform set_config('request.jwt.claim.sub',jugador::text,true);
    insert into public.cuotas(id,temporada_id,autor_id,concepto)
        values(cuota,temporada,jugador,'Inscripción');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos)
        values(temporada,cuota,jugador,2000);

    perform * from public.iniciar_pago_tarjeta(temporada,primero,cuota,2000);
    perform public.asociar_sesion_stripe(primero,'cs_test_' || primero::text);
    perform public.cancelar_pago_tarjeta(primero,'cs_test_' || primero::text);
    perform public.cancelar_pago_tarjeta(primero,'cs_test_' || primero::text);
    if (select estado from public.pagos where id=primero) <> 'cancelado' then
        raise exception 'La sesión caducada seguía reservada';
    end if;
    if (select pago_id from public.iniciar_pago_tarjeta(temporada,segundo,cuota,2000)) <> segundo then
        raise exception 'La cuota no se volvió a abrir';
    end if;
    perform public.asociar_sesion_stripe(segundo,'cs_test_' || segundo::text);
    if not public.confirmar_pago_tarjeta(segundo,'cs_test_' || segundo::text,2000) then
        raise exception 'No se confirmó el pago';
    end if;
    if public.confirmar_pago_tarjeta(segundo,'cs_test_' || segundo::text,2000) then
        raise exception 'Una entrega repetida volvió a confirmar el pago';
    end if;
    perform public.cancelar_pago_tarjeta(segundo,'cs_test_' || segundo::text);
    if not exists(select from public.resumen_caja(temporada)
        where ingresos_centimos = 2000 and por_cobrar_centimos = 0 and salidas_centimos = 0) then
        raise exception 'La caja no contiene un único abono de 20 euros';
    end if;

    set local role service_role;
    select r.reserva into strict reserva1 from public.reservar_recibos_tarjeta(segundo) r;
    if exists(select from public.reservar_recibos_tarjeta(segundo)) then
        raise exception 'Otra ejecución reservó el mismo recibo';
    end if;
    perform public.finalizar_recibo_tarjeta(segundo,reserva1,'rechazado');
    reset role;
    update privado.recibos_tarjeta set reservado_el=now()-interval '15 minutes' where pago=segundo;
    set local role service_role;
    select r.reserva into strict reserva2 from public.reservar_recibos_tarjeta(segundo) r;
    perform public.finalizar_recibo_tarjeta(segundo,reserva1,'aceptado');
    perform public.finalizar_recibo_tarjeta(segundo,reserva2,'incierto');
    reset role;
    update privado.recibos_tarjeta set reservado_el=now()-interval '15 minutes' where pago=segundo;
    set local role service_role;
    select r.reserva into strict reserva2 from public.reservar_recibos_tarjeta(segundo) r;
    perform public.finalizar_recibo_tarjeta(segundo,reserva2,'aceptado');
    if exists(select from public.reservar_recibos_tarjeta(segundo)) then
        raise exception 'Se volvió a reservar el recibo aceptado';
    end if;
    reset role;
    if not exists(select from privado.recibos_tarjeta where pago=segundo and aceptado_el is not null) then
        raise exception 'Falta el registro de aceptación del recibo';
    end if;
    -- Tras una respuesta incierta solo se reintenta dentro de la ventana de
    -- idempotencia. Después necesita conciliación para evitar un segundo envío.
    update privado.recibos_tarjeta set aceptado_el=null, primer_intento=now()-interval '24 hours',
        reservado_el=now()-interval '1 hour' where pago=segundo;
    if exists(select from public.reservar_recibos_tarjeta(segundo)) then
        raise exception 'Se reintentó el recibo fuera de la ventana de deduplicación';
    end if;
    if has_function_privilege('authenticated','public.reservar_recibos_tarjeta(uuid)','EXECUTE')
        or has_function_privilege('anon','public.finalizar_recibo_tarjeta(uuid,uuid,text)','EXECUTE') then
        raise exception 'Las funciones de correo son exclusivas del servidor';
    end if;
end $$;
rollback;
