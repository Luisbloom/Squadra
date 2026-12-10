-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Solo un administrador usa el panel; un responsable normal no puede ni leerlo.
-- El traspaso deja un único responsable y el anterior pasa a entrenador.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    jefe uuid := gen_random_uuid();
    sesion uuid := gen_random_uuid();
    dueno uuid := gen_random_uuid();
    jugador uuid := gen_random_uuid();
begin
    insert into auth.users(id,email,raw_user_meta_data,created_at) values
        (jefe,jefe::text || '@example.test','{"nombre_visible":"Admin"}',now()),
        (dueno,dueno::text || '@example.test','{"nombre_visible":"Responsable"}',now()),
        (jugador,jugador::text || '@example.test','{"nombre_visible":"Jugador"}',now());
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Liga','Equipo','Pista',current_date,current_date+30);
    insert into public.miembros(temporada_id,usuario_id,cargo) values
        (temporada,dueno,'responsable'),(temporada,jugador,'jugador');
    insert into privado.superadmins(usuario_id) values(jefe);
    -- Ser administrador exige una sesión abierta: la del token es la de jefe.
    insert into auth.sessions(id,user_id) values(sesion,jefe);
    perform set_config('request.jwt.claims',json_build_object('session_id',sesion,'aal','aal2',
        'amr',json_build_array(json_build_object('method','totp',
            'timestamp',floor(extract(epoch from statement_timestamp())))))::text,true);
    perform set_config('request.jwt.claim.role','authenticated',true);

    -- Un responsable normal no es administrador y no entra en ninguna función.
    perform set_config('request.jwt.claim.sub',dueno::text,true);
    if public.soy_superadmin() then raise exception 'Un responsable pasó por administrador'; end if;
    begin
        perform * from public.admin_usuarios();
        raise exception 'Un responsable leyó los usuarios';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.admin_estadisticas();
        raise exception 'Un responsable leyó las estadísticas';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.admin_bloquear_usuario(jugador,true);
        raise exception 'Un responsable bloqueó una cuenta';
    exception when insufficient_privilege then null;
    end;
    begin
        perform * from public.admin_pagos();
        raise exception 'Un responsable leyó todos los pagos';
    exception when insufficient_privilege then null;
    end;
    begin
        perform public.admin_cambiar_responsable(temporada,dueno);
        raise exception 'Un responsable usó el traspaso de admin';
    exception when insufficient_privilege then null;
    end;

    perform set_config('request.jwt.claim.sub',jefe::text,true);
    if not public.soy_superadmin() then raise exception 'El administrador no se reconoce'; end if;
    if not exists(select from public.admin_temporadas() t where t.id=temporada and t.responsable_id=dueno and t.miembros=2) then
        raise exception 'El panel no muestra la temporada con su responsable';
    end if;
    if not exists(select from public.admin_usuarios() u where u.id=jefe and u.superadmin) then
        raise exception 'El panel no muestra los usuarios';
    end if;

    if (public.admin_estadisticas()->>'usuarios')::int < 3
       or jsonb_array_length(public.admin_estadisticas()->'altas_por_mes') <> 12
       or (public.admin_estadisticas()->'cargos'->>'jugador')::int < 1 then
        raise exception 'Estadísticas incorrectas: %', public.admin_estadisticas();
    end if;

    perform public.admin_archivar_temporada(temporada,true);
    if (select archivada_el from public.temporadas where id=temporada) is null then
        raise exception 'No archivó la temporada';
    end if;
    perform public.admin_archivar_temporada(temporada,false);

    begin
        perform public.admin_cambiar_responsable(temporada,jefe);
        raise exception 'Hizo responsable a alguien de fuera de la temporada';
    exception when raise_exception then
        if sqlerrm <> 'Selecciona otro miembro de la temporada.' then raise; end if;
    end;
    perform public.admin_cambiar_responsable(temporada,jugador);
    if (select cargo from public.miembros where temporada_id=temporada and usuario_id=jugador) <> 'responsable'
       or (select cargo from public.miembros where temporada_id=temporada and usuario_id=dueno) <> 'entrenador' then
        raise exception 'El traspaso no dejó al nuevo responsable y al anterior de entrenador';
    end if;

    -- Bloquear cierra el acceso; la propia cuenta no se puede bloquear.
    perform public.admin_bloquear_usuario(jugador,true);
    if not exists(select from public.admin_usuarios() u where u.id=jugador and u.bloqueado) then
        raise exception 'La cuenta no quedó bloqueada';
    end if;
    perform public.admin_bloquear_usuario(jugador,false);
    if exists(select from public.admin_usuarios() u where u.id=jugador and u.bloqueado) then
        raise exception 'La cuenta no se desbloqueó';
    end if;
    begin
        perform public.admin_bloquear_usuario(jefe,true);
        raise exception 'El administrador se bloqueó a sí mismo';
    exception when raise_exception then
        if sqlerrm <> 'No puedes bloquear tu propia cuenta.' then raise; end if;
    end;

    -- Cada acción queda en el registro, con quién la hizo.
    if (select count(*) from public.admin_registro() r where r.admin='Admin') <> 5
       or not exists(select from public.admin_registro() r where r.accion='Cambiar responsable'
                     and r.detalle='Nuevo responsable: Jugador') then
        raise exception 'El registro no recoge las acciones: %', (select jsonb_agg(r) from public.admin_registro() r);
    end if;
    if jsonb_typeof(public.admin_sistema()->'tareas') <> 'array'
       or (public.admin_estadisticas()->'mes'->>'altas')::int < 3 then
        raise exception 'Sistema o cifras del mes incorrectos';
    end if;
    perform * from public.admin_pagos();

    if exists(select from pg_proc where pronamespace='public'::regnamespace and prosecdef
              and (proname like 'admin\_%' or proname='soy_superadmin')) then
        raise exception 'Queda una función de admin SECURITY DEFINER en public';
    end if;
end $$;
rollback;
