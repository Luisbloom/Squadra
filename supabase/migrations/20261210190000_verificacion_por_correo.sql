-- Verificación en dos pasos también por correo (10/12).
--   * Cada cuenta elige: app de verificación, código por correo o ambas. Con
--     ambas, al entrar vale cualquiera de las dos.
--   * Quien pierde el móvil pide un código por correo que le deja entrar y
--     quita la app. Si es administrador, el panel queda cerrado 24 horas: el
--     correo es menos fuerte que la app y así un robo del correo no da el panel
--     al momento. El panel sigue exigiendo siempre el código de la app.
-- Una sesión confirmada por correo queda anotada en privado.sesiones_correo;
-- el JWT de Auth no puede decirlo (su aal2 solo sale de la app).
begin;

create table privado.verificacion_correo (
    usuario_id uuid primary key references auth.users on delete cascade,
    activada_el timestamptz not null default now()
);

create table privado.codigos_correo (
    usuario_id uuid primary key references auth.users on delete cascade,
    codigo_hash text,
    quitar_app boolean not null default false,
    caduca_el timestamptz,
    intentos integer not null default 0,
    ultimo_envio timestamptz,
    dia date not null default current_date,
    envios_dia integer not null default 0,
    app_quitada_el timestamptz
);

-- Sin clave foránea a auth.sessions: el id es un uuid aleatorio que no se
-- reutiliza y la comprobación siempre lo cruza con el JWT de la petición.
create table privado.sesiones_correo (
    sesion_id uuid primary key,
    usuario_id uuid not null references auth.users on delete cascade,
    verificada_el timestamptz not null default now()
);
create index on privado.sesiones_correo (usuario_id);

alter table privado.verificacion_correo enable row level security;
alter table privado.codigos_correo enable row level security;
alter table privado.sesiones_correo enable row level security;
revoke all on privado.verificacion_correo, privado.codigos_correo, privado.sesiones_correo
    from public, anon, authenticated, service_role;

-- Una sola regla para la base de datos y las Edge Functions.
create function privado.falta_segundo_paso_de(p_usuario uuid, p_sesion text, p_aal text)
returns boolean language sql stable security definer set search_path = '' as $$
    select p_usuario is not null
       and coalesce(p_aal, '') <> 'aal2'
       and (exists (select 1 from auth.mfa_factors f
                    where f.user_id = p_usuario and f.status = 'verified')
            or exists (select 1 from privado.verificacion_correo where usuario_id = p_usuario))
       and not exists (select 1 from privado.sesiones_correo s
                       where s.usuario_id = p_usuario and s.sesion_id::text = p_sesion);
$$;

create or replace function privado.falta_segundo_paso() returns boolean
language sql stable security definer set search_path = '' as $$
    select privado.falta_segundo_paso_de(auth.uid(), auth.jwt()->>'session_id', auth.jwt()->>'aal');
$$;

-- Lo que la pantalla de entrada necesita saber antes de verificar: es lo
-- único que el pre-request deja pasar sin el segundo paso.
create function privado.estado_segundo_paso() returns jsonb
language sql stable security definer set search_path = '' as $$
    select jsonb_build_object(
        'falta', privado.falta_segundo_paso(),
        'app', exists (select 1 from auth.mfa_factors f
                       where f.user_id = auth.uid() and f.status = 'verified'),
        'correo', exists (select 1 from privado.verificacion_correo where usuario_id = auth.uid()))
    where auth.uid() is not null;
$$;
create function public.estado_segundo_paso() returns jsonb
language sql stable security invoker set search_path = ''
as $$ select privado.estado_segundo_paso() $$;
revoke all on function privado.estado_segundo_paso(), public.estado_segundo_paso()
    from public, anon, authenticated;
grant execute on function privado.estado_segundo_paso(), public.estado_segundo_paso() to authenticated;

create or replace function privado.antes_de_cada_peticion() returns void
language plpgsql stable security invoker set search_path = '' as $$
begin
    if current_setting('request.path', true) = '/rpc/estado_segundo_paso' then
        return;
    end if;
    if privado.falta_segundo_paso() then
        raise exception 'Confirma tu identidad con el código de tu app de verificación.'
            using errcode = '42501';
    end if;
end;
$$;

-- Activar o quitar el correo como método: solo con la sesión ya verificada
-- (el pre-request lo garantiza) y siempre sobre la propia cuenta.
create function privado.usar_verificacion_correo(p_activar boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
    if auth.uid() is null or privado.falta_segundo_paso() then
        raise exception 'Confirma antes tu identidad.' using errcode = '42501';
    end if;
    if p_activar then
        insert into privado.verificacion_correo(usuario_id) values (auth.uid()) on conflict do nothing;
        -- La sesión con la que se activa ya ha demostrado ser de su dueño.
        insert into privado.sesiones_correo(sesion_id, usuario_id)
        values ((auth.jwt()->>'session_id')::uuid, auth.uid()) on conflict do nothing;
    else
        delete from privado.verificacion_correo where usuario_id = auth.uid();
    end if;
end;
$$;
create function public.usar_verificacion_correo(p_activar boolean) returns void
language sql security invoker set search_path = ''
as $$ select privado.usar_verificacion_correo(p_activar) $$;
revoke all on function privado.usar_verificacion_correo(boolean), public.usar_verificacion_correo(boolean)
    from public, anon, authenticated;
grant execute on function privado.usar_verificacion_correo(boolean), public.usar_verificacion_correo(boolean)
    to authenticated;

-- Genera el código (solo la Edge Function, con la clave de servicio, lo ve
-- para enviarlo). Un envío por minuto y cinco al día por cuenta.
create function privado.preparar_codigo_correo(p_usuario uuid, p_quitar_app boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare
    v_fila privado.codigos_correo;
    v_codigo text := lpad(((('x' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))::bit(32)::bigint)
                           % 1000000)::text, 6, '0');
begin
    if p_quitar_app and not exists (select 1 from auth.mfa_factors
                                    where user_id = p_usuario and status = 'verified') then
        raise exception 'Tu cuenta no tiene ninguna app de verificación.';
    end if;
    if not p_quitar_app and not exists (select 1 from privado.verificacion_correo where usuario_id = p_usuario) then
        raise exception 'Tu cuenta no tiene activado el código por correo.';
    end if;
    insert into privado.codigos_correo(usuario_id) values (p_usuario) on conflict do nothing;
    select * into v_fila from privado.codigos_correo where usuario_id = p_usuario for update;
    if v_fila.ultimo_envio > now() - interval '1 minute' then
        raise exception 'Espera un minuto antes de pedir otro código.';
    end if;
    if v_fila.dia = current_date and v_fila.envios_dia >= 5 then
        raise exception 'Has pedido demasiados códigos hoy. Vuelve a intentarlo mañana.';
    end if;
    update privado.codigos_correo set
        codigo_hash = encode(sha256(convert_to(p_usuario::text || ':' || v_codigo, 'UTF8')), 'hex'),
        quitar_app = p_quitar_app,
        caduca_el = now() + interval '15 minutes',
        intentos = 0,
        ultimo_envio = now(),
        envios_dia = case when dia = current_date then envios_dia + 1 else 1 end,
        dia = current_date
    where usuario_id = p_usuario;
    return v_codigo;
end;
$$;

-- Devuelve 'entrar', 'app_quitada', 'incorrecto', 'caducado' o 'sesion'.
-- No lanza errores al fallar: un error desharía la suma de intentos.
-- Cinco intentos por código.
create function privado.confirmar_codigo_correo(p_usuario uuid, p_sesion uuid, p_codigo text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_fila privado.codigos_correo;
begin
    select * into v_fila from privado.codigos_correo where usuario_id = p_usuario for update;
    if v_fila.codigo_hash is null or v_fila.caduca_el <= now() or v_fila.intentos >= 5 then
        return 'caducado';
    end if;
    if not exists (select 1 from auth.sessions where id = p_sesion and user_id = p_usuario) then
        return 'sesion';
    end if;
    if p_codigo is null or encode(sha256(convert_to(p_usuario::text || ':' || p_codigo, 'UTF8')), 'hex')
                           <> v_fila.codigo_hash then
        update privado.codigos_correo set intentos = intentos + 1 where usuario_id = p_usuario;
        return 'incorrecto';
    end if;
    update privado.codigos_correo set codigo_hash = null, caduca_el = null,
        app_quitada_el = case when v_fila.quitar_app then now() else app_quitada_el end
    where usuario_id = p_usuario;
    insert into privado.sesiones_correo(sesion_id, usuario_id) values (p_sesion, p_usuario)
        on conflict do nothing;
    if v_fila.quitar_app then
        delete from auth.mfa_factors where user_id = p_usuario;
        if exists (select 1 from privado.superadmins where usuario_id = p_usuario) then
            perform privado.anotar_accion_sesion(p_usuario, p_sesion,
                'Quitar app de verificación por correo', null, 'Panel cerrado 24 horas');
        end if;
        return 'app_quitada';
    end if;
    return 'entrar';
end;
$$;

create function public.preparar_codigo_correo(p_usuario uuid, p_quitar_app boolean) returns text
language sql security invoker set search_path = ''
as $$ select privado.preparar_codigo_correo(p_usuario, p_quitar_app) $$;
create function public.confirmar_codigo_correo(p_usuario uuid, p_sesion uuid, p_codigo text) returns text
language sql security invoker set search_path = ''
as $$ select privado.confirmar_codigo_correo(p_usuario, p_sesion, p_codigo) $$;
create function public.falta_segundo_paso_de(p_usuario uuid, p_sesion text, p_aal text) returns boolean
language sql stable security invoker set search_path = ''
as $$ select privado.falta_segundo_paso_de(p_usuario, p_sesion, p_aal) $$;
revoke all on function
    privado.preparar_codigo_correo(uuid, boolean), public.preparar_codigo_correo(uuid, boolean),
    privado.confirmar_codigo_correo(uuid, uuid, text), public.confirmar_codigo_correo(uuid, uuid, text),
    public.falta_segundo_paso_de(uuid, text, text)
    from public, anon, authenticated;
revoke all on function privado.falta_segundo_paso_de(uuid, text, text) from public, anon, authenticated;
grant execute on function privado.falta_segundo_paso_de(uuid, text, text) to anon, authenticated, service_role;
grant execute on function
    privado.preparar_codigo_correo(uuid, boolean), public.preparar_codigo_correo(uuid, boolean),
    privado.confirmar_codigo_correo(uuid, uuid, text), public.confirmar_codigo_correo(uuid, uuid, text),
    public.falta_segundo_paso_de(uuid, text, text)
    to service_role;

-- El panel: igual que antes, más el cierre de 24 horas tras quitar la app
-- por correo.
create or replace function privado.vigencia_admin(p_critica boolean) returns integer
language plpgsql stable security definer set search_path = '' as $$
declare
    v_token jsonb := auth.jwt();
    v_ahora bigint := floor(extract(epoch from statement_timestamp()))::bigint;
    v_verificacion bigint;
    v_limite integer := case when p_critica then 300 else 900 end;
begin
    if not privado.soy_superadmin() then
        raise exception 'No tienes permiso para esta operación.' using errcode = '42501';
    end if;
    if exists (select 1 from privado.codigos_correo
               where usuario_id = auth.uid() and app_quitada_el > now() - interval '24 hours') then
        raise exception 'Quitaste la app de verificación con un código por correo: el panel se abre 24 horas después.'
            using errcode = '42501';
    end if;
    if v_token ->> 'aal' is distinct from 'aal2' then
        raise exception 'Confirma antes tu identidad con el código de tu app de verificación.'
            using errcode = '42501';
    end if;

    if jsonb_typeof(v_token -> 'amr') = 'array' then
        select max((metodo ->> 'timestamp')::bigint) into v_verificacion
        from jsonb_array_elements(v_token -> 'amr') as metodos(metodo)
        where metodo ->> 'method' = 'totp'
          and jsonb_typeof(metodo -> 'timestamp') = 'number'
          and metodo ->> 'timestamp' ~ '^[0-9]{1,12}$';
    end if;
    if v_verificacion is null or v_verificacion > v_ahora
       or v_ahora - v_verificacion >= v_limite then
        raise exception 'Confirma de nuevo el código de tu app de verificación.'
            using errcode = '42501';
    end if;
    return v_limite - (v_ahora - v_verificacion)::integer;
end;
$$;

notify pgrst, 'reload schema';
commit;
