-- Los plazos se cuentan desde el TOTP firmado por Auth. La emisión o la
-- renovación del token no prolonga el acceso al panel.
begin;

create function privado.vigencia_admin(p_critica boolean) returns integer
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

create function public.admin_vigencia() returns integer
language sql stable security invoker set search_path = ''
as $$ select privado.vigencia_admin(false) $$;
revoke all on function privado.vigencia_admin(boolean), public.admin_vigencia()
    from public, anon, authenticated;
grant execute on function privado.vigencia_admin(boolean), public.admin_vigencia()
    to authenticated;

create or replace function privado.exigir_superadmin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.vigencia_admin(false);
end;
$$;

-- Las funciones críticas comprueban el plazo más corto antes de operar.

create or replace function privado.admin_bloquear_usuario(p_usuario uuid, p_bloquear boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.vigencia_admin(true);
    if p_bloquear is null then raise exception 'Indica si se bloquea o desbloquea la cuenta.'; end if;
    if p_usuario = (select auth.uid()) then raise exception 'No puedes bloquear tu propia cuenta.'; end if;
    if p_bloquear and exists (select 1 from privado.superadmins where usuario_id = p_usuario) then
        raise exception 'Quita antes el rol de administrador a esa cuenta.';
    end if;
    update auth.users set banned_until = case when p_bloquear then now() + interval '100 years' end
    where id = p_usuario and deleted_at is null;
    if not found then raise exception 'Cuenta no válida.'; end if;
    if p_bloquear then
        delete from auth.sessions where user_id = p_usuario;
        delete from auth.refresh_tokens where user_id = p_usuario::text;
    end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    perform privado.anotar_admin(case when p_bloquear then 'Bloquear cuenta' else 'Desbloquear cuenta' end,
                                 v_nombre, null);
end;
$$;

create or replace function privado.admin_dar_superadmin(p_usuario uuid, p_dar boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.vigencia_admin(true);
    if p_dar is null then raise exception 'Indica si se da o se quita el rol.'; end if;
    if not p_dar and p_usuario = (select auth.uid()) then
        raise exception 'No puedes quitarte el rol a ti mismo.';
    end if;
    if not exists (select 1 from auth.users where id = p_usuario and deleted_at is null) then
        raise exception 'Cuenta no válida.';
    end if;
    if p_dar then
        insert into privado.superadmins(usuario_id) values (p_usuario) on conflict do nothing;
    else
        delete from privado.superadmins where usuario_id = p_usuario;
    end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    perform privado.anotar_admin(case when p_dar then 'Dar rol de administrador' else 'Quitar rol de administrador' end, v_nombre, null);
end;
$$;

create or replace function privado.admin_comprobar_eliminar_usuario(p_usuario uuid) returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_nombre text; v_temporadas text;
begin
    perform privado.vigencia_admin(true);
    if p_usuario = (select auth.uid()) then
        raise exception 'Para borrar tu propia cuenta usa «Eliminar mi cuenta» en Mi perfil.';
    end if;
    if not exists (select 1 from auth.users where id = p_usuario and deleted_at is null) then
        raise exception 'Cuenta no válida.';
    end if;
    if exists (select 1 from privado.superadmins where usuario_id = p_usuario) then
        raise exception 'Quita antes el rol de administrador a esa cuenta.';
    end if;
    select string_agg('«' || t.nombre || '»', ', ') into v_temporadas
    from public.miembros m join public.temporadas t on t.id = m.temporada_id
    where m.usuario_id = p_usuario and m.cargo = 'responsable'
      and exists (select 1 from public.miembros o where o.temporada_id = m.temporada_id and o.usuario_id <> p_usuario);
    if v_temporadas is not null then
        raise exception 'Es responsable de %: cambia antes el responsable.', v_temporadas;
    end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    return v_nombre;
end;
$$;

create or replace function privado.admin_comprobar_eliminar_temporada(p_temporada uuid) returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.vigencia_admin(true);
    select nombre into v_nombre from public.temporadas where id = p_temporada;
    if not found then raise exception 'Temporada no válida.'; end if;
    if exists (select 1 from public.pagos where temporada_id = p_temporada and estado in ('confirmado', 'anulado')) then
        raise exception 'Tiene pagos con recibo, que deben conservarse 6 años: archívala en lugar de borrarla.';
    end if;
    return v_nombre;
end;
$$;

create or replace function privado.admin_cerrar_sesiones(p_usuario uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.vigencia_admin(true);
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    if not found then raise exception 'Cuenta no válida.'; end if;
    delete from auth.sessions where user_id = p_usuario;
    delete from auth.refresh_tokens where user_id = p_usuario::text;
    perform privado.anotar_admin('Cerrar sesiones', v_nombre, null);
end;
$$;

commit;
