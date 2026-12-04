-- Ejecutar en el SQL Editor de un entorno de pruebas. Todo se revierte.
-- Ceder el cargo de responsable y eliminar la cuenta sin romper al equipo.
begin;
do $$
declare
    liga uuid := gen_random_uuid();
    sola uuid := gen_random_uuid();
    archivada uuid := gen_random_uuid();
    futuro uuid := gen_random_uuid();
    gasto uuid := gen_random_uuid();
    ana uuid := gen_random_uuid();
    leo uuid := gen_random_uuid();
    eva uuid := gen_random_uuid();
    zoe uuid := gen_random_uuid();
    correo_leo text := leo::text || '@example.test';
    saldo_antes text;
    saldo_despues text;
    archivos integer;
begin
    insert into auth.users(id,email,raw_user_meta_data) values
        (ana,ana::text || '@example.test','{"nombre_visible":"Ana"}'),
        (leo,correo_leo,'{"nombre_visible":"Leo"}'),
        (eva,eva::text || '@example.test','{"nombre_visible":"Eva"}'),
        (zoe,zoe::text || '@example.test','{"nombre_visible":"Zoe"}');
    insert into auth.identities(provider_id,user_id,identity_data,provider)
        values (leo::text,leo,jsonb_build_object('sub',leo::text,'email',correo_leo),'email');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin,archivada_el) values
        (liga,'Liga','Sala Sur','Pista',current_date-10,current_date+30,null),
        (sola,'Pachangas','Leo FC','Pista',current_date,current_date+30,null),
        (archivada,'Verano','Sala Sur','Pista',current_date-90,current_date-60,now());
    insert into public.miembros(temporada_id,usuario_id,cargo) values
        (liga,ana,'responsable'),(liga,leo,'jugador'),(liga,eva,'capitan'),
        (sola,leo,'responsable'),
        (archivada,leo,'responsable'),(archivada,eva,'jugador');

    -- Leo pagó un gasto que comparte con Ana: el saldo del equipo depende de él.
    insert into public.gastos(id,temporada_id,autor_id,pagador_id,concepto,importe_centimos,fecha,categoria,modalidad)
        values (gasto,liga,leo,leo,'Pista',4000,current_date-1,'alquiler_pista','iguales');
    insert into public.repartos(temporada_id,gasto_id,usuario_id,orden,importe_centimos)
        values (liga,gasto,leo,1,2000),(liga,gasto,ana,2,2000);
    insert into public.gastos(id,temporada_id,autor_id,pagador_id,concepto,importe_centimos,fecha,categoria,modalidad)
        values (gen_random_uuid(),sola,leo,leo,'Balones',1500,current_date,'balones','iguales');
    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria,pabellon)
        values (futuro,liga,ana,'Entreno',current_date+3,'20:00','entrenamiento','Pabellón Norte');
    insert into public.asistencias(temporada_id,actividad_id,usuario_id,asiste) values (liga,futuro,leo,true);
    insert into public.calendarios(temporada_id,usuario_id,token) values (liga,leo,repeat('c',64));
    insert into privado.dispositivos_push(usuario_id,endpoint,p256dh,auth)
        values (leo,'https://push.example.test/' || leo::text,repeat('a',87),repeat('b',22));
    insert into public.invitaciones(temporada_id,correo,cargo,codigo_hash)
        values (archivada,correo_leo,'jugador',sha256(leo::text::bytea));
    select string_agg(g.id::text || ':' || g.importe_centimos || ':' || r.usuario_id || ':' || r.importe_centimos, ',' order by r.orden)
        into saldo_antes
        from public.gastos g join public.repartos r on r.gasto_id = g.id where g.temporada_id = liga;

    -- Nadie con sesión puede llamar al borrado: solo la Edge Function.
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',leo::text,true);
    begin
        perform * from public.eliminar_cuenta(leo,false);
        raise exception 'Un usuario llamó al borrado sin pasar por la Edge Function';
    exception when insufficient_privilege then null;
    end;
    reset role;

    -- Responsable con equipo, aunque la temporada esté archivada: se rechaza.
    set local role service_role;
    begin
        perform * from public.eliminar_cuenta(leo,true);
        raise exception 'Se pudo borrar a un responsable con equipo';
    exception when raise_exception then
        if sqlerrm <> 'Pasa el cargo de responsable a otra persona antes de borrar tu cuenta.' then raise; end if;
    end;
    reset role;

    -- Solo el responsable cede el cargo, y puede hacerlo en una archivada.
    set local role authenticated;
    perform set_config('request.jwt.claim.sub',eva::text,true);
    begin
        perform public.ceder_responsable(archivada,eva);
        raise exception 'Un jugador se hizo responsable';
    exception when insufficient_privilege then null;
    end;
    perform set_config('request.jwt.claim.sub',leo::text,true);
    begin
        perform public.ceder_responsable(archivada,leo);
        raise exception 'El responsable se cedió el cargo a sí mismo';
    exception when raise_exception then null;
    end;
    perform public.ceder_responsable(archivada,eva);
    reset role;
    if (select cargo from public.miembros where temporada_id=archivada and usuario_id=eva) <> 'responsable'
       or (select cargo from public.miembros where temporada_id=archivada and usuario_id=leo) <> 'jugador' then
        raise exception 'Ceder debe intercambiar los cargos';
    end if;

    -- Comprobar no cambia nada.
    set local role service_role;
    select count(*) into archivos from public.eliminar_cuenta(leo,true);
    reset role;
    if archivos <> 0 or not exists (select 1 from public.temporadas where id=sola) then
        raise exception 'Comprobar no debe borrar nada (archivos: %)', archivos;
    end if;

    set local role service_role;
    perform * from public.eliminar_cuenta(leo,false);
    reset role;

    if exists (select 1 from public.temporadas where id=sola) then
        raise exception 'La temporada en solitario sigue existiendo';
    end if;
    if (select nombre_visible from public.perfiles where id=leo) <> 'Usuario eliminado' then
        raise exception 'El perfil no se anonimizó';
    end if;
    if exists (select 1 from auth.users where id=leo and (email is not null or raw_user_meta_data <> '{}'))
       or exists (select 1 from auth.identities where user_id=leo) then
        raise exception 'Quedan datos de acceso de la cuenta';
    end if;
    if exists (select 1 from public.calendarios where usuario_id=leo)
       or exists (select 1 from privado.dispositivos_push where usuario_id=leo)
       or exists (select 1 from public.asistencias where usuario_id=leo)
       or exists (select 1 from public.invitaciones where correo=correo_leo) then
        raise exception 'Quedan datos personales que no afectan al equipo';
    end if;
    select string_agg(g.id::text || ':' || g.importe_centimos || ':' || r.usuario_id || ':' || r.importe_centimos, ',' order by r.orden)
        into saldo_despues
        from public.gastos g join public.repartos r on r.gasto_id = g.id where g.temporada_id = liga;
    if saldo_despues is distinct from saldo_antes then
        raise exception 'Cambiaron los saldos del equipo: % → %', saldo_antes, saldo_despues;
    end if;
    if (select count(*) from public.miembros where temporada_id=liga) <> 3 then
        raise exception 'La plantilla del equipo cambió';
    end if;

    -- Ya no se le convoca ni se le piden cuotas nuevas.
    begin
        insert into public.asistencias(temporada_id,actividad_id,usuario_id,convocado)
            values (liga,futuro,leo,true);
        raise exception 'Se convocó a una cuenta eliminada';
    exception when raise_exception then
        if sqlerrm <> 'Esa persona ha eliminado su cuenta.' then raise; end if;
    end;
    insert into public.cuotas(id,temporada_id,autor_id,concepto)
        values (gasto,liga,ana,'Enero');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos)
        values (liga,gasto,leo,1500),(liga,gasto,eva,1500);
    if (select array_agg(usuario_id) from public.cargos_cuota where cuota_id=gasto) <> array[eva] then
        raise exception 'Se pidió una cuota a una cuenta eliminada';
    end if;

    -- Sin ningún equipo, la cuenta se borra entera.
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values (gen_random_uuid(),'Sola','Zoe FC','Pista',current_date,current_date+30)
        returning id into sola;
    insert into public.miembros(temporada_id,usuario_id,cargo) values (sola,zoe,'responsable');
    set local role service_role;
    perform * from public.eliminar_cuenta(zoe,false);
    reset role;
    if exists (select 1 from auth.users where id=zoe) or exists (select 1 from public.perfiles where id=zoe)
       or exists (select 1 from public.temporadas where id=sola) then
        raise exception 'Una cuenta sin equipos debe desaparecer entera';
    end if;
end;
$$;
rollback;
