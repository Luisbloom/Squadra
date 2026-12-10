-- Pruebas de los dos plazos con una sesión y un administrador de prueba.
begin;
do $$
declare
    jefe uuid := gen_random_uuid();
    sesion uuid := gen_random_uuid();
    ahora bigint := floor(extract(epoch from statement_timestamp()))::bigint;
    token jsonb := jsonb_build_object('sub', jefe, 'session_id', sesion, 'aal', 'aal2', 'iat', ahora);
    amr jsonb;
    edad integer;
    operacion text;
    caducado constant text := 'Confirma de nuevo el código de tu app de verificación.';
begin
    insert into auth.users(id, email, raw_user_meta_data)
        values (jefe, jefe::text || '@example.test', '{"nombre_visible":"Admin"}');
    insert into privado.superadmins(usuario_id) values (jefe);
    insert into auth.sessions(id, user_id) values (sesion, jefe);
    perform set_config('request.jwt.claim.sub', jefe::text, true);

    foreach edad in array array[0, 299, 300, 899] loop
        amr := jsonb_build_array(
            jsonb_build_object('method', 'token_refresh', 'timestamp', ahora),
            jsonb_build_object('method', 'totp', 'timestamp', ahora - edad));
        perform set_config('request.jwt.claims', (token || jsonb_build_object('amr', amr))::text, true);
        if public.admin_vigencia() <> 900 - edad then
            raise exception 'Segundos restantes incorrectos para % segundos de antigüedad', edad;
        end if;
        if edad < 300 then
            perform privado.vigencia_admin(true);
        else
            foreach operacion in array array['bloquear','rol','cerrar','borrar cuenta','borrar temporada'] loop
                begin
                    case operacion
                        when 'bloquear' then perform public.admin_bloquear_usuario(null,true);
                        when 'rol' then perform public.admin_dar_superadmin(null,true);
                        when 'cerrar' then perform public.admin_cerrar_sesiones(null);
                        when 'borrar cuenta' then perform public.admin_comprobar_eliminar_usuario(null);
                        when 'borrar temporada' then perform public.admin_comprobar_eliminar_temporada(null);
                    end case;
                    raise exception 'La operación % aceptó una verificación de % segundos', operacion, edad;
                exception when insufficient_privilege then
                    if sqlerrm <> caducado then raise; end if;
                end;
            end loop;
        end if;
    end loop;

    foreach amr in array array[
        'null'::jsonb, '{}'::jsonb, '[]'::jsonb,
        jsonb_build_array(jsonb_build_object('method','totp','timestamp','inválido')),
        jsonb_build_array(jsonb_build_object('method','password','timestamp',ahora)),
        jsonb_build_array(jsonb_build_object('method','totp','timestamp',ahora + 1)),
        jsonb_build_array(jsonb_build_object('method','totp','timestamp',ahora - 900),
                          jsonb_build_object('method','token_refresh','timestamp',ahora))
    ] loop
        perform set_config('request.jwt.claims', (token || jsonb_build_object('amr', amr))::text, true);
        begin
            perform public.admin_estadisticas();
            raise exception 'El panel aceptó una verificación sin vigencia';
        exception when insufficient_privilege then
            if sqlerrm <> caducado then raise; end if;
        end;
    end loop;
    if has_function_privilege('anon', 'public.admin_vigencia()', 'execute') then
        raise exception 'La consulta de vigencia está abierta a anon';
    end if;
end $$;
rollback;
