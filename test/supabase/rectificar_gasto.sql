begin;
do $$
declare
    liga uuid := gen_random_uuid();
    javi uuid := gen_random_uuid();
    ana uuid := gen_random_uuid();
    marcos uuid := gen_random_uuid();
    gasto uuid := gen_random_uuid();
    operacion uuid := gen_random_uuid();
    cuota uuid := gen_random_uuid();
    archivo jsonb;
begin
    insert into auth.users(id,email,raw_user_meta_data)
    select id,id::text || '@example.test','{"nombre_visible":"Miembro"}'::jsonb from unnest(array[javi,ana,marcos]) id;
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
    values(liga,'Rectificaciones','Club','Sede',current_date,current_date);
    insert into public.miembros(temporada_id,usuario_id,cargo)
    values(liga,javi,'entrenador'),(liga,ana,'responsable'),(liga,marcos,'jugador');
    perform set_config('request.jwt.claim.sub',javi::text,true);
    set local role authenticated;
    perform public.guardar_gasto(liga,gasto,false,'Balones',1000,current_date,'balones',javi,array[ana,marcos],null);
    perform set_config('request.jwt.claim.sub',marcos::text,true);
    begin
        perform public.rectificar_gasto(liga,gasto,0,operacion,'Cambio',1000,current_date,'balones',javi,array[ana],null);
        raise exception 'Se permitió rectificar a un lector';
    exception when insufficient_privilege then null;
    end;
    perform set_config('request.jwt.claim.sub',ana::text,true);
    for i in 1..2 loop
        perform public.rectificar_gasto(liga,gasto,0,operacion,'Balones nuevos',2000,current_date,'balones',javi,array[marcos],null);
    end loop;
    select anterior into strict archivo from public.rectificaciones_gasto where gasto_id=gasto;
    if archivo->>'concepto' <> 'Balones' or jsonb_array_length(archivo->'repartos') <> 2 or
       archivo->'repartos'->0->>'usuario_id' <> ana::text or archivo->'repartos'->1->>'importe_centimos' <> '500' then
        raise exception 'El historial perdió el reparto original';
    end if;
    begin
        perform public.rectificar_gasto(liga,gasto,0,gen_random_uuid(),'Conflicto',1000,current_date,'balones',javi,array[ana],null);
        raise exception 'Se sobrescribió una revisión posterior';
    exception when raise_exception then if sqlerrm not like 'El gasto ha cambiado.%' then raise; end if;
    end;
    perform public.cobrar_saldos(liga,cuota);
    begin
        perform public.rectificar_gasto(liga,gasto,1,gen_random_uuid(),'Menos',1000,current_date,'balones',javi,array[marcos],null);
        raise exception 'Se modificó una deuda que ya tenía un cobro emitido';
    exception when raise_exception then if sqlerrm not like 'Hay cobros o devoluciones%' then raise; end if;
    end;
    if (select count(*) from public.rectificaciones_gasto where gasto_id=gasto) <> 1 or
       (select saldo_centimos from public.saldos where temporada_id=liga and usuario_id=marcos) <> -2000 then
        raise exception 'La rectificación se aplicó parcialmente';
    end if;
    reset role;
end;
$$;
rollback;
