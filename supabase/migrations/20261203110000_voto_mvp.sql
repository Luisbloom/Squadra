-- Voto al MVP: durante las 24 h siguientes al acta, cada convocado vota a otro.
-- La clave (partido, votante) garantiza un voto por cabeza aunque lleguen dos a la vez.
begin;

create table public.votos_mvp (
    actividad_id uuid not null references public.actas (actividad_id) on delete cascade,
    temporada_id uuid not null,
    votante uuid not null,
    votado uuid not null,
    votado_el timestamptz not null default now(),
    primary key (actividad_id, votante),
    check (votante <> votado),
    foreign key (temporada_id, votante) references public.miembros (temporada_id, usuario_id) on delete cascade,
    foreign key (temporada_id, votado) references public.miembros (temporada_id, usuario_id) on delete cascade
);
alter table public.votos_mvp enable row level security;
-- El voto es secreto: cada uno ve solo el suyo.
create policy leer_mi_voto on public.votos_mvp for select to authenticated
    using (votante = (select auth.uid()));
revoke all on public.votos_mvp from public, anon, authenticated;
grant select on public.votos_mvp to authenticated;

create function privado.votar_mvp(p_temporada uuid, p_partido uuid, p_votado uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    cierre timestamptz;
begin
    if auth.uid() is null or privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    if exists (select 1 from public.temporadas where id=p_temporada and archivada_el is not null) then
        raise exception 'La temporada está archivada.';
    end if;
    select voto_hasta into cierre from public.actas where temporada_id=p_temporada and actividad_id=p_partido;
    if cierre is null then raise exception 'Este partido aún no tiene acta.'; end if;
    if cierre <= now() then raise exception 'La votación ya está cerrada.'; end if;
    if p_votado = auth.uid() then raise exception 'No puedes votarte a ti mismo.'; end if;
    if not exists (select 1 from public.asistencias
                   where actividad_id=p_partido and usuario_id=auth.uid() and convocado) then
        raise exception 'Solo votan los convocados.';
    end if;
    if not exists (select 1 from public.asistencias
                   where actividad_id=p_partido and usuario_id=p_votado and convocado) then
        raise exception 'Solo se puede votar a un convocado.';
    end if;
    insert into public.votos_mvp(actividad_id,temporada_id,votante,votado)
        values (p_partido,p_temporada,auth.uid(),p_votado)
        on conflict (actividad_id,votante) do update set votado=excluded.votado, votado_el=now();
end $$;

create function public.votar_mvp(p_temporada uuid, p_partido uuid, p_votado uuid)
returns void language sql security invoker set search_path = '' as $$
    select privado.votar_mvp(p_temporada,p_partido,p_votado)
$$;

-- El recuento solo se conoce al cerrar. Si hay empate, el MVP es compartido.
create function privado.mvp_partido(p_temporada uuid, p_partido uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
    with recuento as (
        select v.votado, count(*) as votos from public.votos_mvp v
        join public.actas a using (actividad_id)
        where v.actividad_id=p_partido and a.temporada_id=p_temporada and a.voto_hasta <= now()
          and privado.mi_rol(p_temporada) is not null
        group by v.votado
    )
    select array(select votado from recuento where votos=(select max(votos) from recuento) order by votado)
$$;
create function public.mvp_partido(public.actividades)
returns uuid[] language sql stable security invoker set search_path = '' as $$
    select privado.mvp_partido($1.temporada_id, $1.id)
$$;

create function public.mi_voto_mvp(public.actividades)
returns uuid language sql stable security invoker set search_path = '' as $$
    select votado from public.votos_mvp where actividad_id=$1.id and votante=(select auth.uid())
$$;

revoke all on function privado.votar_mvp(uuid,uuid,uuid), public.votar_mvp(uuid,uuid,uuid),
    privado.mvp_partido(uuid,uuid), public.mvp_partido(public.actividades), public.mi_voto_mvp(public.actividades)
    from public, anon, authenticated;
grant execute on function privado.votar_mvp(uuid,uuid,uuid), public.votar_mvp(uuid,uuid,uuid),
    privado.mvp_partido(uuid,uuid), public.mvp_partido(public.actividades), public.mi_voto_mvp(public.actividades)
    to authenticated;
commit;
