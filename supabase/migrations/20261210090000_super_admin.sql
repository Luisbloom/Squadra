-- Super admin: panel propio con estadísticas, todas las temporadas y usuarios; archivar
-- o reactivar cualquier temporada y traspasar su responsable. No cambia RLS ni
-- los permisos de las temporadas: solo estas funciones miran la tabla.
-- El alta se hace a mano con SQL (nunca desde la API):
--   insert into privado.superadmins(usuario_id) select id from auth.users where email = '...';
begin;

create table privado.superadmins (
    usuario_id uuid primary key references auth.users(id) on delete cascade
);
revoke all on privado.superadmins from public, anon, authenticated;

create function privado.soy_superadmin() returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (select 1 from privado.superadmins where usuario_id = (select auth.uid()))
$$;

create function privado.exigir_superadmin() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
    if not privado.soy_superadmin() then
        raise exception 'No tienes permiso para esta operación.' using errcode = '42501';
    end if;
end;
$$;
revoke all on function privado.exigir_superadmin() from public, anon, authenticated;

create function privado.admin_temporadas() returns table (
    id uuid, nombre text, nombre_equipo text, fecha_inicio date, fecha_fin date,
    archivada boolean, responsable_id uuid, responsable text, miembros integer
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select t.id, t.nombre, t.nombre_equipo, t.fecha_inicio, t.fecha_fin,
           t.archivada_el is not null,
           r.usuario_id, p.nombre_visible,
           (select count(*)::integer from public.miembros m where m.temporada_id = t.id)
    from public.temporadas t
    left join public.miembros r on r.temporada_id = t.id and r.cargo = 'responsable'
    left join public.perfiles p on p.id = r.usuario_id
    order by t.archivada_el is not null, t.fecha_inicio desc, t.id;
end;
$$;

create function privado.admin_usuarios() returns table (
    id uuid, nombre text, correo text, alta timestamptz, ultimo_acceso timestamptz,
    temporadas integer, superadmin boolean
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select u.id, p.nombre_visible, u.email::text, u.created_at, u.last_sign_in_at,
           (select count(*)::integer from public.miembros m where m.usuario_id = u.id),
           exists (select 1 from privado.superadmins s where s.usuario_id = u.id)
    from auth.users u
    join public.perfiles p on p.id = u.id
    order by u.created_at desc, u.id;
end;
$$;

-- Cifras del panel. Las series cubren los últimos 12 meses, con ceros.
create function privado.admin_estadisticas() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
    v_meses date[] := array(select generate_series(date_trunc('month', now() - interval '11 months'),
                                                   date_trunc('month', now()), interval '1 month')::date);
begin
    perform privado.exigir_superadmin();
    return jsonb_build_object(
        'usuarios', (select count(*) from auth.users where deleted_at is null),
        'activos_30d', (select count(*) from auth.users
                        where deleted_at is null and last_sign_in_at > now() - interval '30 days'),
        'temporadas_activas', (select count(*) from public.temporadas where archivada_el is null),
        'temporadas_archivadas', (select count(*) from public.temporadas where archivada_el is not null),
        'actividades', (select count(*) from public.actividades),
        'partidos_jugados', (select count(*) from public.actas),
        'documentos', (select count(*) from public.fichas_documentos),
        'cobrado_tarjeta', (select coalesce(sum(importe_centimos), 0) from public.pagos
                            where estado = 'confirmado' and metodo = 'tarjeta'),
        'gastos', (select coalesce(sum(importe_centimos), 0) from public.gastos),
        'altas_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                              (select count(*) from auth.users u
                               where date_trunc('month', u.created_at)::date = m)) order by m)
                          from unnest(v_meses) m),
        'cobros_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                              (select coalesce(sum(p.importe_centimos), 0) from public.pagos p
                               where p.estado = 'confirmado'
                                 and date_trunc('month', p.resuelto_el)::date = m)) order by m)
                           from unnest(v_meses) m),
        'actividades_por_mes', (select jsonb_agg(jsonb_build_object('mes', m, 'valor',
                                   (select count(*) from public.actividades a
                                    where date_trunc('month', a.fecha)::date = m)) order by m)
                                from unnest(v_meses) m),
        'cargos', (select coalesce(jsonb_object_agg(cargo, n), '{}') from
                      (select cargo, count(*) n from public.miembros group by cargo) c),
        'metodos', (select coalesce(jsonb_object_agg(metodo, n), '{}') from
                       (select metodo, sum(importe_centimos) n from public.pagos
                        where estado = 'confirmado' group by metodo) c)
    );
end;
$$;

create function privado.admin_miembros(p_temporada uuid) returns table (
    usuario_id uuid, nombre text, cargo text
) language plpgsql stable security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    return query
    select m.usuario_id, p.nombre_visible, m.cargo
    from public.miembros m join public.perfiles p on p.id = m.usuario_id
    where m.temporada_id = p_temporada
    order by m.cargo = 'responsable' desc, p.nombre_visible, m.usuario_id;
end;
$$;

create function privado.admin_archivar_temporada(p_temporada uuid, p_archivar boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    if p_archivar is null then raise exception 'Indica si se archiva o reactiva la temporada.'; end if;
    update public.temporadas set archivada_el = case when p_archivar then coalesce(archivada_el, now()) end
    where id = p_temporada;
    if not found then raise exception 'Temporada no válida.'; end if;
end;
$$;

-- El responsable anterior pasa a entrenador. Mismo bloqueo que exigir_escritura
-- para no cruzarse con escrituras del equipo en curso.
create function privado.admin_cambiar_responsable(p_temporada uuid, p_usuario uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_superadmin();
    perform 1 from public.temporadas where id = p_temporada for update;
    if not found then raise exception 'Temporada no válida.'; end if;
    if not exists (select 1 from public.miembros where temporada_id = p_temporada and usuario_id = p_usuario) then
        raise exception 'Selecciona otro miembro de la temporada.';
    end if;
    update public.miembros set cargo = 'entrenador'
    where temporada_id = p_temporada and cargo = 'responsable' and usuario_id <> p_usuario;
    update public.miembros set cargo = 'responsable'
    where temporada_id = p_temporada and usuario_id = p_usuario;
end;
$$;

create function public.soy_superadmin() returns boolean
language sql stable security invoker set search_path = ''
as $$ select privado.soy_superadmin() $$;
create function public.admin_temporadas() returns table (
    id uuid, nombre text, nombre_equipo text, fecha_inicio date, fecha_fin date,
    archivada boolean, responsable_id uuid, responsable text, miembros integer
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_temporadas() $$;
create function public.admin_usuarios() returns table (
    id uuid, nombre text, correo text, alta timestamptz, ultimo_acceso timestamptz,
    temporadas integer, superadmin boolean
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_usuarios() $$;
create function public.admin_estadisticas() returns jsonb
language sql stable security invoker set search_path = ''
as $$ select privado.admin_estadisticas() $$;
create function public.admin_miembros(p_temporada uuid) returns table (
    usuario_id uuid, nombre text, cargo text
) language sql stable security invoker set search_path = ''
as $$ select * from privado.admin_miembros(p_temporada) $$;
create function public.admin_archivar_temporada(p_temporada uuid, p_archivar boolean) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_archivar_temporada(p_temporada, p_archivar) $$;
create function public.admin_cambiar_responsable(p_temporada uuid, p_usuario uuid) returns void
language sql volatile security invoker set search_path = ''
as $$ select privado.admin_cambiar_responsable(p_temporada, p_usuario) $$;

revoke all on function
    privado.soy_superadmin(), public.soy_superadmin(),
    privado.admin_temporadas(), public.admin_temporadas(),
    privado.admin_usuarios(), public.admin_usuarios(),
    privado.admin_estadisticas(), public.admin_estadisticas(),
    privado.admin_miembros(uuid), public.admin_miembros(uuid),
    privado.admin_archivar_temporada(uuid, boolean), public.admin_archivar_temporada(uuid, boolean),
    privado.admin_cambiar_responsable(uuid, uuid), public.admin_cambiar_responsable(uuid, uuid)
from public, anon, authenticated;
grant execute on function
    privado.soy_superadmin(), public.soy_superadmin(),
    privado.admin_temporadas(), public.admin_temporadas(),
    privado.admin_usuarios(), public.admin_usuarios(),
    privado.admin_estadisticas(), public.admin_estadisticas(),
    privado.admin_miembros(uuid), public.admin_miembros(uuid),
    privado.admin_archivar_temporada(uuid, boolean), public.admin_archivar_temporada(uuid, boolean),
    privado.admin_cambiar_responsable(uuid, uuid), public.admin_cambiar_responsable(uuid, uuid)
to authenticated;

commit;
