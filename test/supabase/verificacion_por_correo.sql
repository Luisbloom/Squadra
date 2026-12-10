-- Verificación por correo: métodos, sesiones confirmadas, intentos y la app perdida.
begin;
do $$
declare
    ana uuid := gen_random_uuid();
    s1 uuid := gen_random_uuid();
    s2 uuid := gen_random_uuid();
    factor uuid := gen_random_uuid();
    codigo text;
    i integer;
begin
    insert into auth.users(id, email, raw_user_meta_data)
        values (ana, ana::text || '@example.test', '{"nombre_visible":"Ana"}');
    insert into auth.sessions(id, user_id) values (s1, ana), (s2, ana);

    -- Sin métodos no hace falta nada.
    if privado.falta_segundo_paso_de(ana, s1::text, 'aal1') then raise exception 'pidió código sin métodos'; end if;

    -- Activar el correo exige sesión verificada y deja confirmada la actual.
    perform set_config('request.jwt.claims', jsonb_build_object('sub', ana, 'session_id', s1, 'aal', 'aal1')::text, true);
    perform public.usar_verificacion_correo(true);
    if privado.falta_segundo_paso_de(ana, s1::text, 'aal1') then raise exception 'bloqueó la sesión que lo activó'; end if;
    if not privado.falta_segundo_paso_de(ana, s2::text, 'aal1') then raise exception 'otra sesión entró sin código'; end if;
    if (public.estado_segundo_paso()->>'correo')::boolean is not true then raise exception 'estado sin correo'; end if;

    -- Una sesión sin confirmar no puede cambiar sus métodos.
    perform set_config('request.jwt.claims', jsonb_build_object('sub', ana, 'session_id', s2, 'aal', 'aal1')::text, true);
    begin
        perform public.usar_verificacion_correo(false);
        raise exception 'quitó el correo sin verificar';
    exception when insufficient_privilege then null;
    end;

    -- Pedir sin app perdida que quitar: no.
    begin
        perform public.preparar_codigo_correo(ana, true);
        raise exception 'mandó código de app perdida sin app';
    exception when raise_exception then
        if sqlerrm not like '%ninguna app%' then raise; end if;
    end;

    -- Cinco intentos y el código muere aunque luego se acierte.
    codigo := public.preparar_codigo_correo(ana, false);
    if codigo !~ '^\d{6}$' then raise exception 'código raro %', codigo; end if;
    for i in 1..5 loop
        if public.confirmar_codigo_correo(ana, s2, case when codigo = '000000' then '111111' else '000000' end) <> 'incorrecto' then
            raise exception 'aceptó un código falso';
        end if;
    end loop;
    if public.confirmar_codigo_correo(ana, s2, codigo) <> 'caducado' then raise exception 'sexto intento aceptado'; end if;
    if (select intentos from privado.codigos_correo where usuario_id = ana) <> 5 then raise exception 'no contó intentos'; end if;

    -- Un envío por minuto.
    begin
        perform public.preparar_codigo_correo(ana, false);
        raise exception 'dejó pedir dos códigos en un minuto';
    exception when raise_exception then
        if sqlerrm not like '%un minuto%' then raise; end if;
    end;

    -- Código bueno: entra esa sesión y ninguna otra.
    update privado.codigos_correo set ultimo_envio = now() - interval '2 minutes' where usuario_id = ana;
    codigo := public.preparar_codigo_correo(ana, false);
    if public.confirmar_codigo_correo(ana, s2, codigo) <> 'entrar' then raise exception 'no entró con el código'; end if;
    if privado.falta_segundo_paso_de(ana, s2::text, 'aal1') then raise exception 's2 sigue bloqueada'; end if;
    if public.confirmar_codigo_correo(ana, s2, codigo) <> 'caducado' then raise exception 'código reutilizable'; end if;

    -- Máximo cinco envíos al día.
    update privado.codigos_correo set ultimo_envio = now() - interval '2 minutes', envios_dia = 5 where usuario_id = ana;
    begin
        perform public.preparar_codigo_correo(ana, false);
        raise exception 'pasó del tope diario';
    exception when raise_exception then
        if sqlerrm not like '%demasiados%' then raise; end if;
    end;

    -- App perdida de un administrador: se quita, se anota y el panel cierra 24 h.
    insert into auth.mfa_factors(id, user_id, friendly_name, factor_type, status, created_at, updated_at)
        values (factor, ana, 'móvil', 'totp', 'verified', now(), now());
    insert into privado.superadmins(usuario_id) values (ana);
    delete from privado.sesiones_correo where usuario_id = ana;
    update privado.codigos_correo set ultimo_envio = null, envios_dia = 0 where usuario_id = ana;
    codigo := public.preparar_codigo_correo(ana, true);
    if public.confirmar_codigo_correo(ana, s1, codigo) <> 'app_quitada' then raise exception 'no quitó la app'; end if;
    if exists (select 1 from auth.mfa_factors where user_id = ana) then raise exception 'la app sigue'; end if;
    if not exists (select 1 from privado.registro_admin where admin_id = ana and accion like 'Quitar app%') then
        raise exception 'no quedó en el registro';
    end if;
    perform set_config('request.jwt.claims', jsonb_build_object('sub', ana, 'session_id', s1, 'aal', 'aal2',
        'amr', jsonb_build_array(jsonb_build_object('method','totp','timestamp', floor(extract(epoch from now()))::bigint)))::text, true);
    begin
        perform public.admin_vigencia();
        raise exception 'el panel abrió antes de 24 horas';
    exception when insufficient_privilege then
        if sqlerrm not like '%24 horas%' then raise; end if;
    end;
    update privado.codigos_correo set app_quitada_el = now() - interval '25 hours' where usuario_id = ana;
    perform public.admin_vigencia();

    -- Nadie más que el servidor genera o confirma códigos.
    if has_function_privilege('authenticated', 'public.preparar_codigo_correo(uuid,boolean)', 'execute')
       or has_function_privilege('authenticated', 'public.confirmar_codigo_correo(uuid,uuid,text)', 'execute')
       or has_function_privilege('anon', 'public.falta_segundo_paso_de(uuid,text,text)', 'execute') then
        raise exception 'funciones del servidor expuestas';
    end if;
end $$;
rollback;
