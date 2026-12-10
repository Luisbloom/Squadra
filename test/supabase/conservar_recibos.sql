-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Un pago confirmado (con recibo) no se borra por ningún camino, y eliminar la
-- cuenta conserva, archivada y anónima, la temporada en solitario que lo tiene.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    vacia uuid := gen_random_uuid();
    yo uuid := gen_random_uuid();
    cuota uuid := gen_random_uuid();
    pago uuid := gen_random_uuid();
begin
    insert into auth.users(id,email,raw_user_meta_data) values
        (yo,yo::text || '@example.test','{"nombre_visible":"Solo"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin) values
        (temporada,'Con recibo','Equipo','Pista',current_date,current_date),
        (vacia,'Sin recibo','Equipo','Pista',current_date,current_date);
    insert into public.miembros(temporada_id,usuario_id,cargo) values
        (temporada,yo,'responsable'),(vacia,yo,'responsable');
    perform set_config('request.jwt.claim.sub',yo::text,true);
    insert into public.cuotas(id,temporada_id,autor_id,concepto) values(cuota,temporada,yo,'Inscripción');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos)
        values(temporada,cuota,yo,2000);
    perform * from public.iniciar_pago_tarjeta(temporada,pago,cuota,2000);
    perform public.asociar_sesion_stripe(pago,'cs_test_' || pago::text);
    perform public.confirmar_pago_tarjeta(pago,'cs_test_' || pago::text,2000);

    begin
        delete from public.pagos where id = pago;
        raise exception 'Se borró un pago con recibo';
    exception when insufficient_privilege then null;
    end;
    begin
        delete from public.cuotas where id = cuota;
        raise exception 'El borrado en cascada se llevó un pago con recibo';
    exception when insufficient_privilege then null;
    end;
    begin
        truncate public.pagos cascade;
        raise exception 'Se vació la tabla de pagos';
    exception when insufficient_privilege then null;
    end;

    perform * from privado.eliminar_cuenta(yo,false);
    if not exists(select from public.pagos where id = pago) then
        raise exception 'Eliminar la cuenta borró el pago con recibo';
    end if;
    if (select archivada_el from public.temporadas where id = temporada) is null then
        raise exception 'La temporada con recibos no quedó archivada';
    end if;
    if exists(select from public.temporadas where id = vacia) then
        raise exception 'La temporada en solitario sin recibos no se borró';
    end if;
    if (select nombre_visible from public.perfiles where id = yo) <> 'Usuario eliminado'
       or (select email from auth.users where id = yo) is not null then
        raise exception 'La cuenta no quedó anonimizada';
    end if;
end $$;
rollback;
