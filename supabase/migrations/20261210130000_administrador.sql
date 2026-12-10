-- Revisión de seguridad del administrador (antes «super admin»):
-- 1. Ser administrador exige además que la sesión siga abierta y que la cuenta
--    no esté bloqueada ni eliminada. Antes, una cuenta bloqueada o con las
--    sesiones cerradas seguía operando con su token hasta que caducaba (1 h).
-- 2. Un administrador no puede bloquear a otro: antes hay que quitarle el rol
--    (igual que para eliminarlo).
-- 3. Las funciones del panel exigen la verificación en dos pasos: el token
--    tiene que venir de una sesión confirmada con el código de una app como
--    Google Authenticator o Duo Mobile (aal2). Con solo la contraseña, no.
-- 4. Los mensajes dicen «administrador».
begin;

create or replace function privado.soy_superadmin() returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (
        select 1
        from privado.superadmins a
        join auth.users u on u.id = a.usuario_id
        join auth.sessions s on s.user_id = u.id
        where a.usuario_id = (select auth.uid())
          and s.id::text = (select auth.jwt()) ->> 'session_id'
          and u.deleted_at is null
          and (u.banned_until is null or u.banned_until <= now())
    )
$$;

create or replace function privado.exigir_superadmin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
    if not privado.soy_superadmin() then
        raise exception 'No tienes permiso para esta operación.' using errcode = '42501';
    end if;
    if coalesce((select auth.jwt()) ->> 'aal', '') <> 'aal2' then
        raise exception 'Confirma antes tu identidad con el código de tu app de verificación.'
            using errcode = '42501';
    end if;
end;
$$;

create or replace function privado.admin_bloquear_usuario(p_usuario uuid, p_bloquear boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.exigir_superadmin();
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

create or replace function privado.admin_comprobar_eliminar_usuario(p_usuario uuid) returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_nombre text; v_temporadas text;
begin
    perform privado.exigir_superadmin();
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

create or replace function privado.admin_dar_superadmin(p_usuario uuid, p_dar boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.exigir_superadmin();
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

commit;
