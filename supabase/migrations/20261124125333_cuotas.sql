-- Cuotas: el responsable pide una cantidad a cada miembro y marca quién la ha
-- pagado (en mano o por Bizum). Cada cargo se paga entero una sola vez.
create table if not exists public.cuotas (
    id uuid primary key,
    temporada_id uuid not null,
    autor_id uuid not null,
    concepto text not null check (btrim(concepto) <> ''),
    creada_el timestamptz not null default now(),
    unique (temporada_id, id),
    foreign key (temporada_id, autor_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists cuotas_por_temporada on public.cuotas (temporada_id, creada_el);
create index if not exists cuotas_por_autor on public.cuotas (temporada_id, autor_id);

create table if not exists public.cargos_cuota (
    temporada_id uuid not null,
    cuota_id uuid not null,
    usuario_id uuid not null,
    importe_centimos bigint not null check (importe_centimos > 0),
    pagado_el timestamptz,
    primary key (cuota_id, usuario_id),
    foreign key (temporada_id, cuota_id) references public.cuotas (temporada_id, id) on delete cascade,
    foreign key (temporada_id, usuario_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists cargos_por_miembro on public.cargos_cuota (temporada_id, usuario_id);

alter table public.cuotas enable row level security;
alter table public.cargos_cuota enable row level security;
drop policy if exists leer_cuotas on public.cuotas;
create policy leer_cuotas on public.cuotas for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
-- Cada miembro ve solo lo suyo; el responsable, todo.
drop policy if exists leer_cargos_cuota on public.cargos_cuota;
create policy leer_cargos_cuota on public.cargos_cuota for select to authenticated
    using (usuario_id = (select auth.uid()) or privado.mi_rol(temporada_id) = 'propietario');
revoke all on public.cuotas, public.cargos_cuota from public, anon, authenticated;
grant select on public.cuotas, public.cargos_cuota to authenticated;

create or replace function privado.crear_cuota(
    p_temporada uuid, p_id uuid, p_concepto text, p_usuarios uuid[], p_importe_centimos bigint
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_cantidad integer := cardinality(p_usuarios);
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.cuotas where id = p_id) then
        if exists (select 1 from public.cuotas where id = p_id and temporada_id = p_temporada) then return p_id; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if btrim(coalesce(p_concepto, '')) = '' then raise exception 'Escribe el concepto de la cuota.'; end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if coalesce(v_cantidad, 0) = 0 or array_ndims(p_usuarios) <> 1 then
        raise exception 'Elige al menos un miembro.';
    end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada
        and usuario_id = any(p_usuarios)) <> v_cantidad then
        raise exception 'La cuota debe ir a miembros distintos de esta temporada.';
    end if;
    insert into public.cuotas(id, temporada_id, autor_id, concepto)
    values (p_id, p_temporada, auth.uid(), btrim(p_concepto));
    insert into public.cargos_cuota(temporada_id, cuota_id, usuario_id, importe_centimos)
    select p_temporada, p_id, persona, p_importe_centimos from unnest(p_usuarios) persona;
    return p_id;
end;
$$;
revoke all on function privado.crear_cuota(uuid, uuid, text, uuid[], bigint) from public, anon, authenticated;

create or replace function privado.marcar_cuota(p_temporada uuid, p_cuota uuid, p_usuario uuid, p_pagado boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    update public.cargos_cuota
    set pagado_el = case when p_pagado then coalesce(pagado_el, now()) end
    where temporada_id = p_temporada and cuota_id = p_cuota and usuario_id = p_usuario;
    if not found then raise exception 'La cuota ya no existe.'; end if;
end;
$$;
revoke all on function privado.marcar_cuota(uuid, uuid, uuid, boolean) from public, anon, authenticated;

create or replace function privado.eliminar_cuota(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.cargos_cuota where temporada_id = p_temporada
        and cuota_id = p_id and pagado_el is not null) then
        raise exception 'Hay pagos marcados en esta cuota; desmárcalos antes de borrarla.';
    end if;
    delete from public.cuotas where temporada_id = p_temporada and id = p_id;
end;
$$;
revoke all on function privado.eliminar_cuota(uuid, uuid) from public, anon, authenticated;

create or replace function public.crear_cuota(p_temporada uuid, p_id uuid, p_concepto text, p_usuarios uuid[], p_importe_centimos bigint)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.crear_cuota(p_temporada, p_id, p_concepto, p_usuarios, p_importe_centimos) $$;
create or replace function public.marcar_cuota(p_temporada uuid, p_cuota uuid, p_usuario uuid, p_pagado boolean)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.marcar_cuota(p_temporada, p_cuota, p_usuario, p_pagado) $$;
create or replace function public.eliminar_cuota(p_temporada uuid, p_id uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.eliminar_cuota(p_temporada, p_id) $$;
revoke all on function public.crear_cuota(uuid, uuid, text, uuid[], bigint), public.marcar_cuota(uuid, uuid, uuid, boolean),
    public.eliminar_cuota(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.crear_cuota(uuid, uuid, text, uuid[], bigint), public.crear_cuota(uuid, uuid, text, uuid[], bigint),
    privado.marcar_cuota(uuid, uuid, uuid, boolean), public.marcar_cuota(uuid, uuid, uuid, boolean),
    privado.eliminar_cuota(uuid, uuid), public.eliminar_cuota(uuid, uuid) to authenticated;
