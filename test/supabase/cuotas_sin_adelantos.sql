-- Ejecutar después de las migraciones. Se usan únicamente cuentas y datos efímeros.
begin;

create function pg_temp.exigir_rechazo(consulta text, motivo text) returns void
language plpgsql as $$
begin
    begin
        execute consulta;
    exception when others then
        if position(motivo in sqlerrm) <> 0 then return; end if;
        raise;
    end;
    raise exception 'Se permitió una operación que debía rechazarse: %', consulta;
end;
$$;

do $$
declare
    temporada uuid := gen_random_uuid();
    responsable uuid := gen_random_uuid();
    jugador uuid := gen_random_uuid();
    cuota uuid := gen_random_uuid();
    tarjeta uuid := gen_random_uuid();
    nueva_tarjeta uuid := gen_random_uuid();
    datos record;
    reintento record;
    reembolso uuid := gen_random_uuid();
    rechazado uuid := gen_random_uuid();
begin
    insert into auth.users(id,email,raw_user_meta_data)
    values (responsable,responsable::text || '@example.test','{"nombre_visible":"Capitana"}'),
           (jugador,jugador::text || '@example.test','{"nombre_visible":"Jugador"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
    values (temporada,'Cuotas exactas','Club','Pista',current_date,current_date);
    insert into public.miembros(temporada_id,usuario_id,cargo)
    values (temporada,responsable,'responsable'),(temporada,jugador,'jugador');

    if to_regprocedure('public.eliminar_gasto(uuid,uuid)') is not null
        or has_table_privilege('authenticated','public.gastos','INSERT,UPDATE,DELETE')
        or has_table_privilege('authenticated','public.repartos','INSERT,UPDATE,DELETE') then
        raise exception 'Se permite modificar directamente el historial de gastos';
    end if;
    if to_regprocedure('public.pagar_cuota(uuid,uuid,uuid,uuid,text)') is not null
        or to_regprocedure('public.pagar_cuota(uuid,uuid,uuid,uuid,text,bigint)') is not null
        or to_regprocedure('public.iniciar_pago_tarjeta(uuid,uuid,uuid)') is not null
        or has_function_privilege('authenticated','public.descartar_checkout_no_creado(uuid)','execute')
        or has_function_privilege('authenticated','public.cancelar_pago_tarjeta(uuid,text)','execute')
        or has_function_privilege('authenticated','public.preparar_checkout(uuid,text,text)','execute') then
        raise exception 'Existe una vía de pago sin importe o de liberación desde el cliente';
    end if;

    if to_regprocedure('public.resolver_pago(uuid,uuid,text)') is not null
        or has_function_privilege('authenticated','public.confirmar_pago_tarjeta(uuid,text,bigint)','execute')
        or has_table_privilege('authenticated','public.pagos','INSERT,UPDATE,DELETE,TRUNCATE') then
        raise exception 'Un cliente puede acreditar o modificar el cobro sin Stripe';
    end if;

    perform set_config('request.jwt.claim.sub',responsable::text,true);
    set local role authenticated;
    perform public.crear_cuota(temporada,cuota,'Pista',array[jugador],array[1000::bigint],null);
    perform public.editar_cargo(temporada,cuota,jugador,1100);
    perform set_config('request.jwt.claim.sub',jugador::text,true);
    perform pg_temp.exigir_rechazo(format('select public.iniciar_pago_tarjeta(%L,%L,%L,null)',
        temporada,tarjeta,cuota), 'ha cambiado');
    perform pg_temp.exigir_rechazo(format('select public.iniciar_pago_tarjeta(%L,%L,%L,1000)',
        temporada,tarjeta,cuota), 'ha cambiado');
    perform pg_temp.exigir_rechazo(format('select public.iniciar_pago_tarjeta(%L,%L,%L,1101)',
        temporada,tarjeta,cuota), 'ha cambiado');
    if exists(select 1 from public.pagos where cuota_id=cuota) then
        raise exception 'Un importe incorrecto dejó un pago o reserva';
    end if;
    perform * from public.iniciar_pago_tarjeta(temporada,tarjeta,cuota,1100);
    reset role;

    -- Un pago asíncrono puede seguir pendiente mucho después de cerrar Checkout.
    update public.pagos set registrado_el = now() - interval '2 days' where id=tarjeta;
    set local role authenticated;
    select * into strict datos from public.iniciar_pago_tarjeta(temporada,gen_random_uuid(),cuota,1100);
    if datos.pago_id <> tarjeta or datos.importe_centimos <> 1100 then raise exception 'Se duplicó la reserva'; end if;
    perform set_config('request.jwt.claim.sub',responsable::text,true);
    perform pg_temp.exigir_rechazo(format('select public.editar_cargo(%L,%L,%L,900)',
        temporada,cuota,jugador), 'pendiente');
    reset role;

    set local role service_role;
    select * into strict datos from public.preparar_checkout(tarjeta,'http://localhost:5301/','primero@example.test');
    select * into strict reintento from public.preparar_checkout(tarjeta,'https://otra.invalid','segundo@example.test');
    if datos is distinct from reintento or datos.concepto <> 'Pista' then
        raise exception 'Cambiaron los parámetros congelados de Checkout';
    end if;
    perform public.asociar_sesion_stripe(tarjeta,'cs_test_unica');
    perform public.asociar_sesion_stripe(tarjeta,'cs_test_unica');
    perform pg_temp.exigir_rechazo(format('select public.asociar_sesion_stripe(%L,''cs_test_otra'')',tarjeta),'sesión');
    perform pg_temp.exigir_rechazo(format('select public.confirmar_pago_tarjeta(%L,''cs_test_otra'',1100)',tarjeta),'sesión');
    perform pg_temp.exigir_rechazo(format('select public.confirmar_pago_tarjeta(%L,''cs_test_unica'',1101)',tarjeta),'importe');
    perform pg_temp.exigir_rechazo(format('select public.cancelar_pago_tarjeta(%L,''cs_test_otra'')',tarjeta),'sesión');
    perform public.descartar_checkout_no_creado(tarjeta);
    reset role;
    if not exists(select 1 from public.pagos where id=tarjeta and estado='pendiente') then
        raise exception 'Se liberó una sesión que seguía abierta';
    end if;
    set local role service_role;
    perform public.cancelar_pago_tarjeta(tarjeta,'cs_test_unica');
    perform pg_temp.exigir_rechazo(format('select public.confirmar_pago_tarjeta(%L,''cs_test_unica'',1100)',tarjeta),'cerrado');
    reset role;

    set local role authenticated;
    perform set_config('request.jwt.claim.sub',jugador::text,true);
    perform * from public.iniciar_pago_tarjeta(temporada,nueva_tarjeta,cuota,1100);
    if not exists (select 1 from public.resumen_caja(temporada) where ingresos_centimos=0 and por_cobrar_centimos=1100)
        then raise exception 'La reserva de Checkout acreditó un ingreso'; end if;
    reset role;
    set local role service_role;
    perform public.confirmar_pago_tarjeta(nueva_tarjeta,'cs_test_segunda',1100);
    reset role;
    set local role authenticated;
    perform pg_temp.exigir_rechazo(format('select public.iniciar_pago_tarjeta(%L,%L,%L,1100)',
        temporada,gen_random_uuid(),cuota),'ya está pagada');
    if not exists (select 1 from public.resumen_caja(temporada) where ingresos_centimos=1100 and por_cobrar_centimos=0)
        then raise exception 'Se cobró un importe distinto del asignado'; end if;
    -- La caja dispone de 1100 y el jugador adelantó 1500 al responsable.
    perform set_config('request.jwt.claim.sub',responsable::text,true);
    perform public.guardar_gasto(temporada,gen_random_uuid(),false,'Balones',1500,current_date,
        'otros',jugador,array[responsable],null);
    perform pg_temp.exigir_rechazo(format('select public.devolver(%L,%L,%L,1101)',
        temporada,reembolso,jugador),'caja');
    perform public.devolver(temporada,reembolso,jugador,1000);
    perform public.devolver(temporada,reembolso,jugador,1000);
    perform pg_temp.exigir_rechazo(format('select public.devolver(%L,%L,%L,999)',
        temporada,reembolso,jugador),'identificador');
    perform pg_temp.exigir_rechazo(format('select public.responder_devolucion(%L,%L,true)',
        temporada,reembolso),'Solo quien');
    perform public.devolver(temporada,rechazado,jugador,100);
    perform set_config('request.jwt.claim.sub',jugador::text,true);
    perform pg_temp.exigir_rechazo(format('select public.devolver(%L,%L,%L,1)',
        temporada,gen_random_uuid(),jugador),'permiso');
    perform public.responder_devolucion(temporada,reembolso,true);
    perform public.responder_devolucion(temporada,reembolso,true);
    perform public.responder_devolucion(temporada,rechazado,false);
    perform pg_temp.exigir_rechazo(format('select public.responder_devolucion(%L,%L,false)',
        temporada,reembolso),'otra respuesta');
    if not exists(select 1 from public.saldos where temporada_id=temporada and usuario_id=jugador and saldo_centimos=500)
        or not exists(select 1 from public.resumen_caja(temporada) where ingresos_centimos=1100 and salidas_centimos=1000)
        then raise exception 'El rechazo o la confirmación duplicada alteraron el saldo o la caja'; end if;
    reset role;
end;
$$;

rollback;
