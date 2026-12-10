begin;

alter table privado.registro_admin
    add column sesion_id uuid,
    add column ip_sesion inet,
    add column navegador text;
revoke all on privado.registro_admin from public, anon, authenticated, service_role;

-- Solo se clasifica la familia del navegador. La cadena completa puede
-- contener texto controlado por el cliente y no hace falta conservarla.
create function privado.anotar_accion_sesion(
    p_admin uuid, p_sesion uuid, p_accion text, p_objetivo text, p_detalle text
) returns void language plpgsql security definer set search_path = '' as $$
declare
    v_ip inet;
    v_navegador text;
begin
    select s.ip, case
        when s.user_agent ~* '(Edg|EdgA|EdgiOS)/' then 'Edge'
        when s.user_agent ~* '(Firefox|FxiOS)/' then 'Firefox'
        when s.user_agent ~* '(Chrome|CriOS)/' then 'Chrome'
        when s.user_agent ~* 'Safari/' then 'Safari'
        when s.user_agent ~* 'Dart/' then 'Aplicación'
        when s.user_agent is not null then 'Otro'
    end into v_ip, v_navegador
    from auth.sessions s where s.id = p_sesion and s.user_id = p_admin;

    insert into privado.registro_admin(admin_id, sesion_id, ip_sesion, navegador, accion, objetivo, detalle)
    values (p_admin, p_sesion, v_ip, v_navegador, p_accion, p_objetivo, p_detalle);
end;
$$;
revoke all on function privado.anotar_accion_sesion(uuid,uuid,text,text,text)
    from public, anon, authenticated, service_role;

create or replace function privado.anotar_admin(p_accion text, p_objetivo text, p_detalle text)
returns void language sql security definer set search_path = '' as $$
    select privado.anotar_accion_sesion(auth.uid(), (auth.jwt()->>'session_id')::uuid,
                                         p_accion, p_objetivo, p_detalle)
$$;

create function privado.admin_registrar_entrada() returns void
language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    perform privado.anotar_admin('Entrar al panel', null, null);
end;
$$;
create function public.admin_registrar_entrada() returns void
language sql security invoker set search_path = ''
as $$ select privado.admin_registrar_entrada() $$;
revoke all on function public.admin_registrar_entrada(), privado.admin_registrar_entrada()
    from public, anon, authenticated, service_role;
grant execute on function public.admin_registrar_entrada(), privado.admin_registrar_entrada() to authenticated;

-- Storage ya se ha limpiado. La parte de base de datos del borrado y su
-- asiento comparten transacción. La clave de servicio solo vive en la Edge.
create function privado.finalizar_borrado_admin(
    p_admin uuid, p_sesion uuid, p_accion text, p_id uuid, p_nombre text, p_archivos integer
) returns void language plpgsql security definer set search_path = '' as $$
begin
    -- El rol y la sesión pueden haberse revocado mientras se limpiaba Storage.
    -- Mantenerlos bloqueados en modo compartido hasta completar la transacción.
    perform 1 from privado.superadmins a
        join auth.users u on u.id = a.usuario_id
        join auth.sessions s on s.user_id = u.id
        where a.usuario_id = p_admin and s.id = p_sesion and u.deleted_at is null
          and (u.banned_until is null or u.banned_until <= now())
        for share of a, u, s;
    if not found then
        raise exception 'La sesión ya no tiene acceso al panel.' using errcode = '42501';
    end if;
    if p_accion = 'eliminar_usuario' then
        perform 1 from auth.users where id = p_id for update;
        if p_id = p_admin or exists (select from privado.superadmins where usuario_id = p_id) then
            raise exception 'Esa cuenta de administración está protegida.' using errcode = '42501';
        end if;
        perform privado.eliminar_cuenta(p_id, false);
        perform privado.anotar_accion_sesion(p_admin, p_sesion, 'Eliminar cuenta', p_nombre, null);
    elsif p_accion = 'eliminar_temporada' then
        perform privado.admin_eliminar_temporada(p_id, false);
        perform privado.anotar_accion_sesion(p_admin, p_sesion, 'Eliminar temporada', p_nombre,
                                             p_archivos || ' documentos borrados');
    else
        raise exception 'Acción no válida.';
    end if;
end;
$$;
create function public.admin_finalizar_borrado(
    p_admin uuid, p_sesion uuid, p_accion text, p_id uuid, p_nombre text, p_archivos integer
) returns void language sql security invoker set search_path = ''
as $$ select privado.finalizar_borrado_admin(p_admin, p_sesion, p_accion, p_id, p_nombre, p_archivos) $$;
revoke all on function public.admin_finalizar_borrado(uuid,uuid,text,uuid,text,integer),
    privado.finalizar_borrado_admin(uuid,uuid,text,uuid,text,integer) from public, anon, authenticated;
grant execute on function public.admin_finalizar_borrado(uuid,uuid,text,uuid,text,integer),
    privado.finalizar_borrado_admin(uuid,uuid,text,uuid,text,integer) to service_role;

-- Se conserva ON DELETE SET NULL de la FK a auth.users. Al borrar la cuenta
-- por esa vía también se desvincula su contexto técnico del asiento.
create function privado.proteger_registro_admin() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    if tg_op = 'UPDATE' then
        if pg_trigger_depth() > 1 and old.admin_id is not null and new.admin_id is null
           and (to_jsonb(old) - 'admin_id') = (to_jsonb(new) - 'admin_id')
           and not exists (select 1 from auth.users where id = old.admin_id) then
            new.sesion_id := null;
            new.ip_sesion := null;
            new.navegador := null;
            return new;
        end if;
    end if;
    raise exception 'El registro de administración es de solo escritura por inserción.'
        using errcode = '42501';
end;
$$;
revoke all on function privado.proteger_registro_admin() from public, anon, authenticated, service_role;
create trigger proteger_asiento before update or delete on privado.registro_admin
    for each row execute function privado.proteger_registro_admin();
create trigger proteger_registro before truncate on privado.registro_admin
    for each statement execute function privado.proteger_registro_admin();

commit;
