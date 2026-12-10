-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Control total del administrador: cada acción la rechaza a cualquier otra
-- cuenta, respeta los límites (responsables, recibos, cuentas descuadradas) y
-- queda en el registro.
begin;
do $$
declare
    liga uuid := gen_random_uuid();
    copa uuid := gen_random_uuid();
    vacia uuid := gen_random_uuid();
    jefe uuid := gen_random_uuid();
    sesion uuid := gen_random_uuid();
    amr json := json_build_array(json_build_object(
        'method', 'totp', 'timestamp', floor(extract(epoch from statement_timestamp()))));
    dueno uuid := gen_random_uuid();
    jugador uuid := gen_random_uuid();
    suelto uuid := gen_random_uuid();
    cuota uuid := gen_random_uuid();
    pago uuid := gen_random_uuid();
    actividad uuid := gen_random_uuid();
begin
    insert into auth.users(id,email,raw_user_meta_data) values
        (jefe,jefe::text || '@example.test','{"nombre_visible":"Admin"}'),
        (dueno,dueno::text || '@example.test','{"nombre_visible":"Responsable"}'),
        (jugador,jugador::text || '@example.test','{"nombre_visible":"Jugador"}'),
        (suelto,suelto::text || '@example.test','{"nombre_visible":"Suelto"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin) values
        (liga,'Liga','Equipo','Pista',current_date,current_date+60),
        (copa,'Copa','Equipo','Pista',current_date,current_date+60),
        (vacia,'Vacía','Equipo','Pista',current_date,current_date+60);
    insert into public.miembros(temporada_id,usuario_id,cargo) values
        (liga,dueno,'responsable'),(liga,jugador,'jugador'),(liga,suelto,'jugador'),
        (copa,dueno,'responsable'),(vacia,dueno,'responsable');
    insert into privado.superadmins(usuario_id) values(jefe);
    -- Ser administrador exige una sesión abierta: la del token es la de jefe.
    insert into auth.sessions(id,user_id) values(sesion,jefe);
    perform set_config('request.jwt.claims',json_build_object('session_id',sesion,'aal','aal2','amr',amr)::text,true);
    perform set_config('request.jwt.claim.role','authenticated',true);

    -- Un pago con recibo en la Copa.
    perform set_config('request.jwt.claim.sub',dueno::text,true);
    insert into public.cuotas(id,temporada_id,autor_id,concepto) values(cuota,copa,dueno,'Inscripción');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos) values(copa,cuota,dueno,2000);
    perform * from public.iniciar_pago_tarjeta(copa,pago,cuota,2000);
    perform public.asociar_sesion_stripe(pago,'cs_test_' || pago::text);
    perform public.confirmar_pago_tarjeta(pago,'cs_test_' || pago::text,2000);

    -- Un responsable normal no puede usar nada de esto.
    begin
        perform public.admin_comprobar_eliminar_usuario(suelto);
        raise exception 'Un responsable pidió borrar una cuenta';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.admin_quitar_miembro(liga,suelto);
        raise exception 'Un responsable usó el quitar miembro de admin';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.admin_dar_superadmin(dueno,true);
        raise exception 'Un responsable se hizo administrador';
    exception when insufficient_privilege then null;
    end;

    perform set_config('request.jwt.claim.sub',jefe::text,true);

    -- Eliminar cuentas: ni la propia, ni otro administrador, ni un responsable con equipo.
    begin
        perform public.admin_comprobar_eliminar_usuario(jefe);
        raise exception 'Dejó borrar la propia cuenta desde el panel';
    exception when raise_exception then
        if sqlerrm not like 'Para borrar tu propia cuenta%' then raise; end if;
    end;
    begin
        perform public.admin_comprobar_eliminar_usuario(dueno);
        raise exception 'Dejó borrar a un responsable con equipo';
    exception when raise_exception then
        if sqlerrm not like 'Es responsable de «Liga»%' then raise; end if;
    end;
    perform public.admin_dar_superadmin(suelto,true);
    begin
        perform public.admin_comprobar_eliminar_usuario(suelto);
        raise exception 'Dejó borrar a otro administrador';
    exception when raise_exception then
        if sqlerrm <> 'Quita antes el rol de administrador a esa cuenta.' then raise; end if;
    end;
    perform public.admin_dar_superadmin(suelto,false);
    begin
        perform public.admin_dar_superadmin(jefe,false);
        raise exception 'El administrador se quitó el rol a sí mismo';
    exception when raise_exception then null;
    end;
    if public.admin_comprobar_eliminar_usuario(suelto) <> 'Suelto' then
        raise exception 'No dejó borrar una cuenta normal';
    end if;

    -- Cuentas y plantillas.
    perform public.admin_renombrar_usuario(suelto,'  Renombrado ');
    if (select nombre_visible from public.perfiles where id=suelto) <> 'Renombrado' then
        raise exception 'No cambió el nombre';
    end if;
    perform public.admin_cerrar_sesiones(suelto);
    perform public.admin_cambiar_cargo(liga,jugador,'capitan');
    begin
        perform public.admin_cambiar_cargo(liga,dueno,'jugador');
        raise exception 'Cambió el cargo del responsable';
    exception when raise_exception then null;
    end;

    -- Quien tiene movimientos no se puede quitar; quien no, sí.
    perform set_config('request.jwt.claim.sub',jugador::text,true);
    perform public.guardar_actividad(liga,actividad,false,'Entreno',current_date+1,'10:00','11:00',
        'entrenamiento','Pista','Calle',null,'','');
    perform set_config('request.jwt.claim.sub',jefe::text,true);
    begin
        perform public.admin_quitar_miembro(liga,jugador);
        raise exception 'Quitó a un miembro con actividades';
    exception when raise_exception then
        if sqlerrm not like 'Tiene actividades%' then raise; end if;
    end;
    perform public.admin_quitar_miembro(liga,suelto);
    if exists(select from public.miembros where temporada_id=liga and usuario_id=suelto) then
        raise exception 'No quitó al miembro';
    end if;

    -- Actividades.
    if not exists(select from public.admin_actividades() a where a.id=actividad and a.autor='Jugador') then
        raise exception 'El panel no lista la actividad';
    end if;
    perform public.admin_eliminar_actividad(liga,actividad);
    if exists(select from public.actividades where id=actividad) then raise exception 'No borró la actividad'; end if;

    -- Editar y eliminar temporadas (la de recibos, no).
    perform public.admin_editar_temporada(liga,'Liga 2027','Equipo','Pista',current_date,current_date+90,'');
    if (select nombre from public.temporadas where id=liga) <> 'Liga 2027' then raise exception 'No editó'; end if;
    begin
        perform public.admin_comprobar_eliminar_temporada(copa);
        raise exception 'Dejó borrar una temporada con recibos';
    exception when raise_exception then
        if sqlerrm not like 'Tiene pagos con recibo%' then raise; end if;
    end;
    if public.admin_comprobar_eliminar_temporada(vacia) <> 'Vacía' then
        raise exception 'No dejó borrar una temporada sin recibos';
    end if;
    perform * from privado.admin_eliminar_temporada(vacia,false);
    if exists(select from public.temporadas where id=vacia) then raise exception 'No borró la temporada'; end if;
    begin
        perform * from privado.admin_eliminar_temporada(copa,false);
        raise exception 'El borrado directo se llevó un pago con recibo';
    exception when insufficient_privilege then null;
    end;

    -- Las funciones de borrado con archivos solo las usa el servidor.
    if has_function_privilege('authenticated','public.admin_eliminar_temporada(uuid,boolean)','execute')
       or has_function_privilege('authenticated','public.registrar_accion_admin(uuid,text,text,text)','execute') then
        raise exception 'Una función del servidor está abierta a las sesiones';
    end if;

    if (select count(*) from public.admin_registro() r where r.admin='Admin') <> 8 then
        raise exception 'El registro no recoge las acciones: %', (select jsonb_agg(r) from public.admin_registro() r);
    end if;
    if exists(select from pg_proc where pronamespace='public'::regnamespace and prosecdef and proname like 'admin\_%') then
        raise exception 'Queda una función de admin SECURITY DEFINER en public';
    end if;

    -- Un administrador no bloquea a otro sin quitarle antes el rol.
    perform public.admin_dar_superadmin(suelto,true);
    begin
        perform public.admin_bloquear_usuario(suelto,true);
        raise exception 'Bloqueó a otro administrador';
    exception when raise_exception then
        if sqlerrm <> 'Quita antes el rol de administrador a esa cuenta.' then raise; end if;
    end;

    -- Sin el código de la app de verificación (solo contraseña), no.
    perform set_config('request.jwt.claims',json_build_object('session_id',sesion,'aal','aal1')::text,true);
    begin
        perform public.admin_usuarios();
        raise exception 'Entró al panel sin la verificación en dos pasos';
    exception when insufficient_privilege then
        if sqlerrm not like 'Confirma antes tu identidad%' then raise; end if;
    end;

    -- Un token de otra sesión, o de una cuenta bloqueada, ya no sirve.
    perform set_config('request.jwt.claims',json_build_object('session_id',gen_random_uuid(),'aal','aal2','amr',amr)::text,true);
    if public.soy_superadmin() then raise exception 'Valió un token de una sesión cerrada'; end if;
    perform set_config('request.jwt.claims',json_build_object('session_id',sesion,'aal','aal2','amr',amr)::text,true);
    update auth.users set banned_until = now() + interval '1 day' where id = jefe;
    begin
        perform public.admin_usuarios();
        raise exception 'Una cuenta bloqueada siguió administrando';
    exception when insufficient_privilege then null;
    end;
end $$;
rollback;
