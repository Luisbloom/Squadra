-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- El recibo en PDF solo existe para un pago confirmado y solo lo ve quien pagó
-- y el servidor (que lo adjunta al correo).
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    pagador uuid := gen_random_uuid();
    companero uuid := gen_random_uuid();
    cuota uuid := gen_random_uuid();
    pago uuid := gen_random_uuid();
    r record;
begin
    insert into auth.users(id,email,raw_user_meta_data) values
        (pagador,pagador::text || '@example.test','{"nombre_visible":"Lucía Peña"}'),
        (companero,companero::text || '@example.test','{"nombre_visible":"Compañero"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Liga de prueba','Equipo de prueba','Pista',current_date,current_date);
    insert into public.miembros(temporada_id,usuario_id,cargo)
        values(temporada,pagador,'responsable'),(temporada,companero,'jugador');
    perform set_config('request.jwt.claim.sub',pagador::text,true);
    insert into public.cuotas(id,temporada_id,autor_id,concepto)
        values(cuota,temporada,pagador,'Inscripción');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos)
        values(temporada,cuota,pagador,2000);

    perform * from public.iniciar_pago_tarjeta(temporada,pago,cuota,2000);
    perform public.asociar_sesion_stripe(pago,'cs_test_' || pago::text);
    if exists(select from public.datos_recibo(pago)) then
        raise exception 'Hay recibo de un pago que aún no está confirmado';
    end if;
    perform public.confirmar_pago_tarjeta(pago,'cs_test_' || pago::text,2000);

    select * into strict r from public.datos_recibo(pago);
    if r.importe_centimos <> 2000 or r.concepto <> 'Inscripción' or r.pagador <> 'Lucía Peña'
        or r.equipo <> 'Equipo de prueba' or r.metodo <> 'tarjeta'
        or r.numero not like 'R-________-' || upper(left(replace(pago::text,'-',''),8)) then
        raise exception 'Datos del recibo incorrectos: %', r;
    end if;

    perform set_config('request.jwt.claim.sub',companero::text,true);
    if exists(select from public.datos_recibo(pago)) then
        raise exception 'Un compañero ve el recibo de otro';
    end if;

    perform set_config('request.jwt.claim.sub','',true);
    perform set_config('request.jwt.claim.role','service_role',true);
    if not exists(select from public.datos_recibo(pago)) then
        raise exception 'El servidor no puede adjuntar el recibo';
    end if;

    if has_function_privilege('anon','public.datos_recibo(uuid)','execute') then
        raise exception 'Una sesión anónima puede pedir recibos';
    end if;
end;
$$;
rollback;
