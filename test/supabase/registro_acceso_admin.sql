-- Contrato de autorización y conservación del registro. Solo datos de prueba.
begin;

do $$
declare
    jefe uuid := gen_random_uuid();
    sesion uuid := gen_random_uuid();
    liga uuid := gen_random_uuid();
    entrada bigint;
begin
    insert into auth.users(id,email,raw_user_meta_data)
        values (jefe,jefe::text || '@example.test','{"nombre_visible":"Administración"}');
    insert into auth.sessions(id,user_id,ip,user_agent)
        values (sesion,jefe,'192.0.2.1','Mozilla/5.0 Firefox/120.0');
    perform set_config('request.jwt.claim.sub',jefe::text,true);
    perform set_config('request.jwt.claims',jsonb_build_object(
        'session_id',sesion,'aal','aal2','amr',jsonb_build_array(jsonb_build_object(
            'method','totp','timestamp',floor(extract(epoch from statement_timestamp())))))::text,true);
    begin
        perform public.admin_registrar_entrada();
        raise exception 'Se anotó como administrador una cuenta sin ese rol';
    exception when insufficient_privilege then null;
    end;

    insert into privado.superadmins(usuario_id) values(jefe);
    perform public.admin_registrar_entrada();
    select id into strict entrada from privado.registro_admin
    where admin_id=jefe and sesion_id=sesion and accion='Entrar al panel'
        and ip_sesion='192.0.2.1'::inet and navegador='Firefox';

    if has_function_privilege('anon','public.admin_registrar_entrada()','execute')
       or has_function_privilege('authenticated',
              'public.admin_finalizar_borrado(uuid,uuid,text,uuid,text,integer)','execute')
       or has_table_privilege('service_role','privado.registro_admin','update,delete,truncate') then
        raise exception 'Permisos incorrectos sobre el registro';
    end if;
    begin
        update privado.registro_admin set detalle='cambio' where id=entrada;
        raise exception 'Se modificó el registro';
    exception when insufficient_privilege then null;
    end;
    begin
        delete from privado.registro_admin where id=entrada;
        raise exception 'Se eliminó un asiento';
    exception when insufficient_privilege then null;
    end;
    if not exists (
        select from pg_trigger where tgrelid='privado.registro_admin'::regclass
            and tgname='proteger_registro' and tgenabled='O' and tgtype & 32 = 32
    ) then raise exception 'Falta la protección de TRUNCATE'; end if;

    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(liga,'Liga del registro','Equipo','Pista',current_date,current_date+1);
    perform public.admin_finalizar_borrado(jefe,sesion,'eliminar_temporada',liga,'Liga del registro',0);
    if exists (select from public.temporadas where id=liga) or not exists (
        select from privado.registro_admin where admin_id=jefe and sesion_id=sesion
            and accion='Eliminar temporada' and ip_sesion='192.0.2.1'::inet and navegador='Firefox'
    ) then raise exception 'El borrado o su registro con sesión no se completó'; end if;

    delete from auth.users where id=jefe;
    if not exists (select from privado.registro_admin where id=entrada and admin_id is null
        and sesion_id is null and ip_sesion is null and navegador is null) then
        raise exception 'El asiento de la cuenta eliminada debe conservarse sin su contexto técnico';
    end if;
end;
$$;
rollback;
