-- Enlace privado de calendario (.ics) por miembro y temporada. El token es
-- largo y aleatorio; se puede cambiar, y desaparece al salir de la temporada.
begin;

create table public.calendarios (
    temporada_id uuid not null,
    usuario_id uuid not null,
    token text not null unique check (length(token) = 64),
    creado_el timestamptz not null default now(),
    primary key (temporada_id, usuario_id),
    foreign key (temporada_id, usuario_id) references public.miembros (temporada_id, usuario_id) on delete cascade
);
alter table public.calendarios enable row level security;
create policy leer_mi_calendario on public.calendarios for select to authenticated
    using (usuario_id = (select auth.uid()));
revoke all on public.calendarios from public, anon, authenticated;
grant select on public.calendarios to authenticated;

create function privado.token_calendario() returns text language sql volatile set search_path = '' as $$
    select replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
$$;

-- Devuelve el token del enlace; con p_renovar, uno nuevo (el anterior deja de valer).
create function privado.enlace_calendario(p_temporada uuid, p_renovar boolean)
returns text language plpgsql security definer set search_path = '' as $$
declare
    actual text;
begin
    if auth.uid() is null or privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    insert into public.calendarios(temporada_id, usuario_id, token)
        values (p_temporada, auth.uid(), privado.token_calendario())
        on conflict (temporada_id, usuario_id) do update
            set token = case when p_renovar then excluded.token else public.calendarios.token end,
                creado_el = case when p_renovar then now() else public.calendarios.creado_el end
        returning token into actual;
    return actual;
end $$;

create function public.enlace_calendario(p_temporada uuid, p_renovar boolean default false)
returns text language sql security invoker set search_path = '' as $$
    select privado.enlace_calendario(p_temporada, p_renovar)
$$;

-- Solo para la Edge Function (clave de servicio): la agenda de quien tiene el token.
create function public.agenda_por_token(p_token text)
returns jsonb language sql stable security definer set search_path = '' as $$
    select jsonb_build_object(
        'temporada', t.nombre,
        'equipo', t.nombre_equipo,
        'actividades', coalesce((
            select jsonb_agg(jsonb_build_object(
                'id', a.id, 'titulo', a.titulo, 'categoria', a.categoria,
                'fecha', a.fecha, 'inicio', a.hora_inicio, 'fin', a.hora_fin,
                'convocatoria', a.hora_convocatoria, 'pabellon', a.pabellon,
                'direccion', a.direccion, 'notas', a.notas,
                'convocado', exists (select 1 from public.asistencias s
                    where s.actividad_id = a.id and s.usuario_id = c.usuario_id and s.convocado)
            ) order by a.fecha, a.hora_inicio)
            from public.actividades a where a.temporada_id = c.temporada_id
        ), '[]'::jsonb)
    )
    from public.calendarios c join public.temporadas t on t.id = c.temporada_id
    where c.token = p_token and length(p_token) = 64
$$;

revoke all on function privado.token_calendario(), privado.enlace_calendario(uuid,boolean),
    public.enlace_calendario(uuid,boolean), public.agenda_por_token(text)
    from public, anon, authenticated;
grant execute on function privado.enlace_calendario(uuid,boolean), public.enlace_calendario(uuid,boolean)
    to authenticated;
grant execute on function public.agenda_por_token(text) to service_role;
commit;
