-- Panel de administración completo: registro de cada acción del super admin,
-- cifras con comparación mensual, pagos de toda la plataforma (solo lectura:
-- se conservan por ley), bloqueo de cuentas y estado del sistema.
begin;

create table privado.registro_admin (
    id bigint generated always as identity primary key,
    admin_id uuid references auth.users(id) on delete set null,
    accion text not null,
    objetivo text,
    detalle text,
    creado_el timestamptz not null default now()
);
revoke all on privado.registro_admin from public, anon, authenticated;

create function privado.anotar_admin(p_accion text, p_objetivo text, p_detalle text) returns void
language sql security definer set search_path = '' as $$
    insert into privado.registro_admin(admin_id, accion, objetivo, detalle)
    values ((select auth.uid()), p_accion, p_objetivo, p_detalle)
$$;
revoke all on function privado.anotar_admin(text, text, text) from public, anon, authenticated;

-- Acciones existentes, ahora anotadas -------------------------------------------
create or replace function privado.admin_archivar_temporada(p_temporada uuid, p_archivar boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.exigir_superadmin();
    if p_archivar is null then raise exception 'Indica si se archiva o reactiva la temporada.'; end if;
    update public.temporadas set archivada_el = case when p_archivar then coalesce(archivada_el, now()) end
    where id = p_temporada returning nombre into v_nombre;
    if not found then raise exception 'Temporada no válida.'; end if;
    perform privado.anotar_admin(case when p_archivar then 'Archivar temporada' else 'Reactivar temporada' end,
                                 v_nombre, null);
end;
$$;

create or replace function privado.admin_cambiar_responsable(p_temporada uuid, p_usuario uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text; v_nuevo text;
begin
    perform privado.exigir_superadmin();
    select nombre into v_nombre from public.temporadas where id = p_temporada for update;
    if not found then raise exception 'Temporada no válida.'; end if;
    if not exists (select 1 from public.miembros where temporada_id = p_temporada and usuario_id = p_usuario) then
        raise exception 'Selecciona otro miembro de la temporada.';
    end if;
    update public.miembros set cargo = 'entrenador'
    where temporada_id = p_temporada and cargo = 'responsable' and usuario_id <> p_usuario;
    update public.miembros set cargo = 'responsable'
    where temporada_id = p_temporada and usuario_id = p_usuario;
    select nombre_visible into v_nuevo from public.perfiles where id = p_usuario;
    perform privado.anotar_admin('Cambiar responsable', v_nombre, 'Nuevo responsable: ' || v_nuevo);
end;
$$;

-- Bloquear o desbloquear una cuenta ----------------------------------------------
-- Cierra sus sesiones al bloquear. No sirve para la propia cuenta ni para
-- cuentas eliminadas (ya están bloqueadas para siempre).
create function privado.admin_bloquear_usuario(p_usuario uuid, p_bloquear boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
    perform privado.exigir_superadmin();
    if p_bloquear is null then raise exception 'Indica si se bloquea o desbloquea la cuenta.'; end if;
    if p_usuario = (select auth.uid()) then raise exception 'No puedes bloquear tu propia cuenta.'; end if;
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

-- Listados más completos (cambia el tipo devuelto: se recrean) -------------------
drop function public.admin_temporadas();
drop function privado.admin_temporadas();
create function privado.admin_temporadas() returns table (
    id uuid, nombre text, nombre_equipo text, fecha_inicio date, fecha_fin date,
    archivada boolean, responsable_id uuid, responsable text, miembros integer,
    actividades integer, cobrado bigint, gastos bigint
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select t.id, t.nombre, t.nombre_equipo, t.fecha_inicio, t.fecha_fin,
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

drop function public.admin_usuarios();
drop function privado.admin_usuarios();
create function privado.admin_usuarios() returns table (
    id uuid, nombre text, correo text, alta timestamptz, ultimo_acceso timestamptz,
    temporadas integer, superadmin boolean, bloqueado boolean, eliminado boolean
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select u.id, p.nombre_visible, u.email::text, u.created_at, u.last_sign_in_at,
           (select count(*)::integer from public.miembros m where m.usuario_id = u.id),
           exists (select 1 from privado.superadmins s where s.usuario_id = u.id),
           u.deleted_at is null and coalesce(u.banned_until > now(), false),
           u.deleted_at is not null
    from auth.users u
    join public.perfiles p on p.id = u.id
    order by u.created_at desc, u.id;
end;
$$;

-- Pagos de toda la plataforma (los 1000 más recientes) -------------------------
create function privado.admin_pagos() returns table (
    id uuid, fecha timestamptz, temporada text, pagador text, concepto text,
    importe bigint, metodo text, estado text
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select x.id, x.registrado_el, t.nombre, pd.nombre_visible,
           coalesce(q.concepto, 'Pago a ' || coalesce(pa.nombre_visible, 'la caja')),
           x.importe_centimos, x.metodo, x.estado
    from public.pagos x
    join public.temporadas t on t.id = x.temporada_id
    join public.perfiles pd on pd.id = x.de_id
    left join public.perfiles pa on pa.id = x.a_id
    left join public.cuotas q on q.temporada_id = x.temporada_id and q.id = x.cuota_id
    order by x.registrado_el desc, x.id
    limit 1000;
end;
$$;

create function privado.admin_registro() returns table (
    fecha timestamptz, admin text, accion text, objetivo text, detalle text
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select r.creado_el, coalesce(p.nombre_visible, 'Cuenta borrada'), r.accion, r.objetivo, r.detalle
    from privado.registro_admin r left join public.perfiles p on p.id = r.admin_id
    order by r.id desc limit 500;
end;
$$;

-- Estado del sistema: tareas programadas, colas y almacenamiento ----------------
create function privado.admin_sistema() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return jsonb_build_object(
        'tareas', (select coalesce(jsonb_agg(jsonb_build_object(
                'nombre', j.jobname, 'programa', j.schedule, 'activa', j.active,
                'ultima', (select max(d.start_time) from cron.job_run_details d where d.jobid = j.jobid),
                'ultimo_estado', (select d.status from cron.job_run_details d where d.jobid = j.jobid
                                  order by d.start_time desc limit 1),
                'ok_24h', (select count(*) from cron.job_run_details d where d.jobid = j.jobid
                           and d.start_time > now() - interval '24 hours' and d.status = 'succeeded'),
                'fallos_24h', (select count(*) from cron.job_run_details d where d.jobid = j.jobid
                               and d.start_time > now() - interval '24 hours' and d.status = 'failed')
            ) order by j.jobname), '[]') from cron.job j),
        'cola_push', (select count(*) from privado.cola_push),
        'dispositivos_push', (select count(*) from privado.dispositivos_push),
        'recibos_sin_enviar', (select count(*) from privado.recibos_tarjeta where aceptado_el is null),
        'almacenamiento', (select coalesce(jsonb_agg(jsonb_build_object(
                'bucket', b.bucket_id, 'archivos', b.n, 'bytes', b.bytes) order by b.bucket_id), '[]')
            from (select o.bucket_id, count(*) n, coalesce(sum((o.metadata->>'size')::bigint), 0) bytes
                  from storage.objects o group by o.bucket_id) b)
    );
end;
$$;

-- Cifras: además de lo anterior, este mes frente al anterior, gastos por mes,
-- pagos por estado y próximas actividades de toda la plataforma.
create or replace function privado.admin_estadisticas() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
    v_meses date[] := array(select generate_series(date_trunc('month', now() - interval '11 months'),
                                                   date_trunc('month', now()), interval '1 month')::date);
    v_mes date := date_trunc('month', now())::date;
    v_anterior date := (date_trunc('month', now()) - interval '1 month')::date;
begin
    perform privado.exigir_superadmin();
    return jsonb_build_object(
        'usuarios', (select count(*) from auth.users where deleted_at is null),
        'activos_30d', (select count(*) from auth.users
                        where deleted_at is null and last_sign_in_at > now() - interval '30 days'),
        'temporadas_activas', (select count(*) from public.temporadas where archivada_el is null),
        'temporadas_archivadas', (select count(*) from public.temporadas where archivada_el is not null),
        'miembros', (select count(*) from public.miembros),
        'actividades', (select count(*) from public.actividades),
        'partidos_jugados', (select count(*) from public.actas),
        'documentos', (select count(*) from public.fichas_documentos),
        'cobrado_tarjeta', (select coalesce(sum(importe_centimos), 0) from public.pagos
                            where estado = 'confirmado' and metodo = 'tarjeta'),
        'cobrado', (select coalesce(sum(importe_centimos), 0) from public.pagos where estado = 'confirmado'),
        'gastos', (select coalesce(sum(importe_centimos), 0) from public.gastos),
        'mes', jsonb_build_object(
            'altas', (select count(*) from auth.users where created_at >= v_mes),
            'cobrado', (select coalesce(sum(importe_centimos), 0) from public.pagos
                        where estado = 'confirmado' and resuelto_el >= v_mes),
            'gastos', (select coalesce(sum(importe_centimos), 0) from public.gastos where fecha >= v_mes),
            'actividades', (select count(*) from public.actividades
                            where fecha >= v_mes and fecha < v_mes + interval '1 month')),
        'mes_anterior', jsonb_build_object(
            'altas', (select count(*) from auth.users where created_at >= v_anterior and created_at < v_mes),
            'cobrado', (select coalesce(sum(importe_centimos), 0) from public.pagos
                        where estado = 'confirmado' and resuelto_el >= v_anterior and resuelto_el < v_mes),
            'gastos', (select coalesce(sum(importe_centimos), 0) from public.gastos
                       where fecha >= v_anterior and fecha < v_mes),
            'actividades', (select count(*) from public.actividades where fecha >= v_anterior and fecha < v_mes)),
        'altas_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                              (select count(*) from auth.users u
                               where date_trunc('month', u.created_at)::date = m)) order by m)
                          from unnest(v_meses) m),
        'cobros_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                              (select coalesce(sum(p.importe_centimos), 0) from public.pagos p
                               where p.estado = 'confirmado'
                                 and date_trunc('month', p.resuelto_el)::date = m)) order by m)
                           from unnest(v_meses) m),
        'gastos_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                              (select coalesce(sum(g.importe_centimos), 0) from public.gastos g
                               where date_trunc('month', g.fecha)::date = m)) order by m)
                           from unnest(v_meses) m),
        'actividades_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                                   (select count(*) from public.actividades a
                                    where date_trunc('month', a.fecha)::date = m)) order by m)
                                from unnest(v_meses) m),
        'cargos', (select coalesce(jsonb_object_agg(cargo, n), '{}') from
                      (select cargo, count(*) n from public.miembros group by cargo) c),
        'metodos', (select coalesce(jsonb_object_agg(metodo, n), '{}') from
                       (select metodo, sum(importe_centimos) n from public.pagos
                        where estado = 'confirmado' group by metodo) c),
        'pagos_por_estado', (select coalesce(jsonb_object_agg(estado, n), '{}') from
                                (select estado, count(*) n from public.pagos group by estado) c),
        'categorias', (select coalesce(jsonb_object_agg(categoria, n), '{}') from
                          (select categoria, count(*) n from public.actividades group by categoria) c),
        'proximas', (select coalesce(jsonb_agg(jsonb_build_object(
                         'fecha', a.fecha, 'hora', to_char(a.hora_inicio, 'HH24:MI'), 'titulo', a.titulo,
                         'categoria', a.categoria, 'temporada', t.nombre) order by a.fecha, a.hora_inicio), '[]')
                     from (select * from public.actividades where fecha >= current_date
                           order by fecha, hora_inicio limit 8) a
                     join public.temporadas t on t.id = a.temporada_id)
    );
end;
$$;

-- Envoltorios para PostgREST ------------------------------------------------------
create function public.admin_temporadas() returns table (
    id uuid, nombre text, nombre_equipo text, fecha_inicio date, fecha_fin date,
    archivada boolean, responsable_id uuid, responsable text, miembros integer,
    actividades integer, cobrado bigint, gastos bigint
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_temporadas() $$;
create function public.admin_usuarios() returns table (
    id uuid, nombre text, correo text, alta timestamptz, ultimo_acceso timestamptz,
    temporadas integer, superadmin boolean, bloqueado boolean, eliminado boolean
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_usuarios() $$;
create function public.admin_pagos() returns table (
    id uuid, fecha timestamptz, temporada text, pagador text, concepto text,
    importe bigint, metodo text, estado text
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_pagos() $$;
create function public.admin_registro() returns table (
    fecha timestamptz, admin text, accion text, objetivo text, detalle text
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_registro() $$;
create function public.admin_sistema() returns jsonb
language sql stable security invoker set search_path = ''
as $$ select privado.admin_sistema() $$;
create function public.admin_bloquear_usuario(p_usuario uuid, p_bloquear boolean) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_bloquear_usuario(p_usuario, p_bloquear) $$;

revoke all on function
    privado.admin_temporadas(), public.admin_temporadas(),
    privado.admin_usuarios(), public.admin_usuarios(),
    privado.admin_pagos(), public.admin_pagos(),
    privado.admin_registro(), public.admin_registro(),
    privado.admin_sistema(), public.admin_sistema(),
    privado.admin_bloquear_usuario(uuid, boolean), public.admin_bloquear_usuario(uuid, boolean)
from public, anon, authenticated;
grant execute on function
    privado.admin_temporadas(), public.admin_temporadas(),
    privado.admin_usuarios(), public.admin_usuarios(),
    privado.admin_pagos(), public.admin_pagos(),
    privado.admin_registro(), public.admin_registro(),
    privado.admin_sistema(), public.admin_sistema(),
    privado.admin_bloquear_usuario(uuid, boolean), public.admin_bloquear_usuario(uuid, boolean)
to authenticated;

commit;
