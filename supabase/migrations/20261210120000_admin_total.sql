-- Super admin con control total: eliminar cuentas y temporadas, editar
-- temporadas, gestionar plantillas y actividades, renombrar, cerrar sesiones y
-- dar o quitar el rol de super admin. Todo queda en privado.registro_admin.
-- Los borrados con archivos los hace la Edge Function «admin»: primero pide
-- permiso con la sesión del super admin (admin_comprobar_*) y luego borra con
-- la clave de servicio. Los pagos con recibo siguen sin poder borrarse.
begin;

-- Registro desde la Edge Function (con la clave de servicio no hay auth.uid()).
create function privado.registrar_accion_admin(p_admin uuid, p_accion text, p_objetivo text, p_detalle text)
returns void language sql security definer set search_path = '' as $$
    insert into privado.registro_admin(admin_id, accion, objetivo, detalle)
    values (p_admin, p_accion, p_objetivo, p_detalle)
$$;
create function public.registrar_accion_admin(p_admin uuid, p_accion text, p_objetivo text, p_detalle text)
returns void language sql security invoker set search_path = ''
as $$ select privado.registrar_accion_admin(p_admin, p_accion, p_objetivo, p_detalle) $$;
revoke all on function privado.registrar_accion_admin(uuid, text, text, text),
    public.registrar_accion_admin(uuid, text, text, text) from public, anon, authenticated;
grant execute on function privado.registrar_accion_admin(uuid, text, text, text),
    public.registrar_accion_admin(uuid, text, text, text) to service_role;

-- Eliminar cuentas ---------------------------------------------------------------
create function privado.admin_comprobar_eliminar_usuario(p_usuario uuid) returns text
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
        raise exception 'Quita antes el rol de super admin a esa cuenta.';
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

-- Eliminar temporadas ------------------------------------------------------------
create function privado.admin_comprobar_eliminar_temporada(p_temporada uuid) returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.exigir_superadmin();
    select nombre into v_nombre from public.temporadas where id = p_temporada;
    if not found then raise exception 'Temporada no válida.'; end if;
    if exists (select 1 from public.pagos where temporada_id = p_temporada and estado in ('confirmado', 'anulado')) then
        raise exception 'Tiene pagos con recibo, que deben conservarse 6 años: archívala en lugar de borrarla.';
    end if;
    return v_nombre;
end;
$$;

-- Solo la Edge Function «admin» (clave de servicio), después de comprobar.
-- p_comprobar = true devuelve los archivos que borrar; false lo borra todo.
create function privado.admin_eliminar_temporada(p_temporada uuid, p_comprobar boolean)
returns table (bucket text, ruta text)
language plpgsql security definer set search_path = '' as $$
begin
    perform 1 from public.temporadas where id = p_temporada for update;
    if not found then raise exception 'Temporada no válida.'; end if;
    if p_comprobar then
        return query select o.bucket_id::text, o.name::text from storage.objects o
            where o.bucket_id = 'documentos-temporada' and split_part(o.name, '/', 1) = p_temporada::text;
        return;
    end if;
    -- El trigger conservar_pagos sigue impidiendo borrar pagos con recibo.
    delete from public.pagos where temporada_id = p_temporada;
    delete from public.salidas_caja where temporada_id = p_temporada;
    delete from public.cuotas where temporada_id = p_temporada;
    delete from public.gastos where temporada_id = p_temporada;
    delete from public.fichas_documentos where temporada_id = p_temporada;
    delete from public.actividades where temporada_id = p_temporada;
    delete from public.invitaciones where temporada_id = p_temporada;
    delete from public.miembros where temporada_id = p_temporada;
    delete from public.temporadas where id = p_temporada;
end;
$$;
create function public.admin_eliminar_temporada(p_temporada uuid, p_comprobar boolean)
returns table (bucket text, ruta text) language sql security invoker set search_path = ''
as $$ select * from privado.admin_eliminar_temporada(p_temporada, p_comprobar) $$;
revoke all on function privado.admin_eliminar_temporada(uuid, boolean),
    public.admin_eliminar_temporada(uuid, boolean) from public, anon, authenticated;
grant execute on function privado.admin_eliminar_temporada(uuid, boolean),
    public.admin_eliminar_temporada(uuid, boolean) to service_role;

-- Cuentas ------------------------------------------------------------------------
create function privado.admin_renombrar_usuario(p_usuario uuid, p_nombre text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_antes text;
begin
    perform privado.exigir_superadmin();
    select nombre_visible into v_antes from public.perfiles where id = p_usuario;
    if not found then raise exception 'Cuenta no válida.'; end if;
    update public.perfiles set nombre_visible = btrim(p_nombre) where id = p_usuario;
    perform privado.anotar_admin('Cambiar nombre', v_antes, 'Ahora: ' || btrim(p_nombre));
end;
$$;

create function privado.admin_dar_superadmin(p_usuario uuid, p_dar boolean) returns void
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
    perform privado.anotar_admin(case when p_dar then 'Dar super admin' else 'Quitar super admin' end, v_nombre, null);
end;
$$;

create function privado.admin_cerrar_sesiones(p_usuario uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.exigir_superadmin();
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    if not found then raise exception 'Cuenta no válida.'; end if;
    delete from auth.sessions where user_id = p_usuario;
    delete from auth.refresh_tokens where user_id = p_usuario::text;
    perform privado.anotar_admin('Cerrar sesiones', v_nombre, null);
end;
$$;

-- Temporadas y plantillas --------------------------------------------------------
create function privado.admin_editar_temporada(
    p_temporada uuid, p_nombre text, p_nombre_equipo text, p_sede text,
    p_fecha_inicio date, p_fecha_fin date, p_descripcion text
) returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    perform 1 from public.temporadas where id = p_temporada for update;
    if not found then raise exception 'Temporada no válida.'; end if;
    update public.temporadas set nombre = btrim(p_nombre), nombre_equipo = btrim(p_nombre_equipo),
        sede = btrim(p_sede), fecha_inicio = p_fecha_inicio, fecha_fin = p_fecha_fin,
        descripcion = nullif(btrim(p_descripcion), '')
    where id = p_temporada;
    perform privado.anotar_admin('Editar temporada', btrim(p_nombre), null);
end;
$$;

create function privado.admin_cambiar_cargo(p_temporada uuid, p_usuario uuid, p_cargo text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text; v_temporada text;
begin
    perform privado.exigir_superadmin();
    if p_cargo is null or p_cargo not in ('entrenador', 'capitan', 'jugador') then
        raise exception 'Selecciona entrenador, capitán o jugador.';
    end if;
    select nombre into v_temporada from public.temporadas where id = p_temporada for update;
    update public.miembros set cargo = p_cargo
    where temporada_id = p_temporada and usuario_id = p_usuario and cargo <> 'responsable';
    if not found then raise exception 'Para cambiar al responsable, elige otro con «Cambiar responsable».'; end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    perform privado.anotar_admin('Cambiar cargo', v_temporada, v_nombre || ': ' || p_cargo);
end;
$$;

-- Solo si no tiene movimientos: quitarlo descuadraría las cuentas del equipo.
create function privado.admin_quitar_miembro(p_temporada uuid, p_usuario uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text; v_temporada text;
begin
    perform privado.exigir_superadmin();
    select nombre into v_temporada from public.temporadas where id = p_temporada for update;
    if not found then raise exception 'Temporada no válida.'; end if;
    if exists (select 1 from public.miembros where temporada_id = p_temporada and usuario_id = p_usuario
               and cargo = 'responsable') then
        raise exception 'No se puede quitar al responsable: cambia antes el responsable.';
    end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    begin
        delete from public.miembros where temporada_id = p_temporada and usuario_id = p_usuario;
    exception when foreign_key_violation then
        raise exception 'Tiene actividades, gastos, cuotas o pagos en la temporada: quitarlo descuadraría las cuentas.';
    end;
    if not found then raise exception 'Esa persona no está en la temporada.'; end if;
    perform privado.anotar_admin('Quitar miembro', v_temporada, v_nombre);
end;
$$;

-- Actividades --------------------------------------------------------------------
create function privado.admin_actividades() returns table (
    id uuid, temporada_id uuid, temporada text, fecha date, hora text, titulo text,
    categoria text, autor text, con_acta boolean
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select a.id, a.temporada_id, t.nombre, a.fecha, to_char(a.hora_inicio, 'HH24:MI'), a.titulo,
           a.categoria, p.nombre_visible, exists (select 1 from public.actas x where x.actividad_id = a.id)
    from public.actividades a
    join public.temporadas t on t.id = a.temporada_id
    left join public.perfiles p on p.id = a.autor_id
    order by a.fecha desc, a.hora_inicio desc, a.id
    limit 1000;
end;
$$;

create function privado.admin_eliminar_actividad(p_temporada uuid, p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_titulo text; v_temporada text;
begin
    perform privado.exigir_superadmin();
    select nombre into v_temporada from public.temporadas where id = p_temporada for update;
    delete from public.actividades where temporada_id = p_temporada and id = p_id returning titulo into v_titulo;
    if not found then raise exception 'Actividad no válida.'; end if;
    perform privado.anotar_admin('Eliminar actividad', v_temporada, v_titulo);
end;
$$;

-- El listado de temporadas trae también sede y descripción, para editarlas.
drop function public.admin_temporadas();
drop function privado.admin_temporadas();
create function privado.admin_temporadas() returns table (
    id uuid, nombre text, nombre_equipo text, sede text, descripcion text, fecha_inicio date, fecha_fin date,
    archivada boolean, responsable_id uuid, responsable text, miembros integer,
    actividades integer, cobrado bigint, gastos bigint
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select t.id, t.nombre, t.nombre_equipo, t.sede, t.descripcion, t.fecha_inicio, t.fecha_fin,
           t.archivada_el is not null, r.usuario_id, p.nombre_visible,
           (select count(*)::integer from public.miembros m where m.temporada_id = t.id),
           (select count(*)::integer from public.actividades a where a.temporada_id = t.id),
           (select coalesce(sum(x.importe_centimos), 0)::bigint from public.pagos x
            where x.temporada_id = t.id and x.estado = 'confirmado'),
           (select coalesce(sum(g.importe_centimos), 0)::bigint from public.gastos g where g.temporada_id = t.id)
    from public.temporadas t
    left join public.miembros r on r.temporada_id = t.id and r.cargo = 'responsable'
    left join public.perfiles p on p.id = r.usuario_id
    order by t.archivada_el is not null, t.fecha_inicio desc, t.id;
end;
$$;
create function public.admin_temporadas() returns table (
    id uuid, nombre text, nombre_equipo text, sede text, descripcion text, fecha_inicio date, fecha_fin date,
    archivada boolean, responsable_id uuid, responsable text, miembros integer,
    actividades integer, cobrado bigint, gastos bigint
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_temporadas() $$;
revoke all on function privado.admin_temporadas(), public.admin_temporadas() from public, anon, authenticated;
grant execute on function privado.admin_temporadas(), public.admin_temporadas() to authenticated;

-- Envoltorios para PostgREST ------------------------------------------------------
create function public.admin_comprobar_eliminar_usuario(p_usuario uuid) returns text
language sql stable security invoker set search_path = ''
as $$ select privado.admin_comprobar_eliminar_usuario(p_usuario) $$;
create function public.admin_comprobar_eliminar_temporada(p_temporada uuid) returns text
language sql stable security invoker set search_path = ''
as $$ select privado.admin_comprobar_eliminar_temporada(p_temporada) $$;
create function public.admin_renombrar_usuario(p_usuario uuid, p_nombre text) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_renombrar_usuario(p_usuario, p_nombre) $$;
create function public.admin_dar_superadmin(p_usuario uuid, p_dar boolean) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_dar_superadmin(p_usuario, p_dar) $$;
create function public.admin_cerrar_sesiones(p_usuario uuid) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_cerrar_sesiones(p_usuario) $$;
create function public.admin_editar_temporada(
    p_temporada uuid, p_nombre text, p_nombre_equipo text, p_sede text,
    p_fecha_inicio date, p_fecha_fin date, p_descripcion text
) returns void language sql volatile security invoker set search_path = ''
as $$ select privado.admin_editar_temporada(p_temporada, p_nombre, p_nombre_equipo, p_sede,
                                            p_fecha_inicio, p_fecha_fin, p_descripcion) $$;
create function public.admin_cambiar_cargo(p_temporada uuid, p_usuario uuid, p_cargo text) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_cambiar_cargo(p_temporada, p_usuario, p_cargo) $$;
create function public.admin_quitar_miembro(p_temporada uuid, p_usuario uuid) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_quitar_miembro(p_temporada, p_usuario) $$;
create function public.admin_actividades() returns table (
    id uuid, temporada_id uuid, temporada text, fecha date, hora text, titulo text,
    categoria text, autor text, con_acta boolean
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_actividades() $$;
create function public.admin_eliminar_actividad(p_temporada uuid, p_id uuid) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_eliminar_actividad(p_temporada, p_id) $$;

revoke all on function
    privado.admin_comprobar_eliminar_usuario(uuid), public.admin_comprobar_eliminar_usuario(uuid),
    privado.admin_comprobar_eliminar_temporada(uuid), public.admin_comprobar_eliminar_temporada(uuid),
    privado.admin_renombrar_usuario(uuid, text), public.admin_renombrar_usuario(uuid, text),
    privado.admin_dar_superadmin(uuid, boolean), public.admin_dar_superadmin(uuid, boolean),
    privado.admin_cerrar_sesiones(uuid), public.admin_cerrar_sesiones(uuid),
    privado.admin_editar_temporada(uuid, text, text, text, date, date, text),
    public.admin_editar_temporada(uuid, text, text, text, date, date, text),
    privado.admin_cambiar_cargo(uuid, uuid, text), public.admin_cambiar_cargo(uuid, uuid, text),
    privado.admin_quitar_miembro(uuid, uuid), public.admin_quitar_miembro(uuid, uuid),
    privado.admin_actividades(), public.admin_actividades(),
    privado.admin_eliminar_actividad(uuid, uuid), public.admin_eliminar_actividad(uuid, uuid)
from public, anon, authenticated;
grant execute on function
    privado.admin_comprobar_eliminar_usuario(uuid), public.admin_comprobar_eliminar_usuario(uuid),
    privado.admin_comprobar_eliminar_temporada(uuid), public.admin_comprobar_eliminar_temporada(uuid),
    privado.admin_renombrar_usuario(uuid, text), public.admin_renombrar_usuario(uuid, text),
    privado.admin_dar_superadmin(uuid, boolean), public.admin_dar_superadmin(uuid, boolean),
    privado.admin_cerrar_sesiones(uuid), public.admin_cerrar_sesiones(uuid),
    privado.admin_editar_temporada(uuid, text, text, text, date, date, text),
    public.admin_editar_temporada(uuid, text, text, text, date, date, text),
    privado.admin_cambiar_cargo(uuid, uuid, text), public.admin_cambiar_cargo(uuid, uuid, text),
    privado.admin_quitar_miembro(uuid, uuid), public.admin_quitar_miembro(uuid, uuid),
    privado.admin_actividades(), public.admin_actividades(),
    privado.admin_eliminar_actividad(uuid, uuid), public.admin_eliminar_actividad(uuid, uuid)
to authenticated;

commit;
