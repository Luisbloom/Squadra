-- Liquidación: pagos hechos entre miembros para dejar las cuentas a cero.
-- El saldo pendiente es pagado − asignado + enviado − recibido.
create table if not exists public.transferencias (
    id uuid primary key,
    temporada_id uuid not null,
    de_id uuid not null,
    a_id uuid not null,
    importe_centimos bigint not null check (importe_centimos > 0),
    registrada_por uuid not null,
    registrada_el timestamptz not null default now(),
    check (de_id <> a_id),
    foreign key (temporada_id, de_id) references public.miembros (temporada_id, usuario_id),
    foreign key (temporada_id, a_id) references public.miembros (temporada_id, usuario_id),
    foreign key (temporada_id, registrada_por) references public.miembros (temporada_id, usuario_id)
);
create index if not exists transferencias_por_temporada on public.transferencias (temporada_id, registrada_el);
create index if not exists transferencias_por_receptor on public.transferencias (temporada_id, a_id);
create index if not exists transferencias_por_autor on public.transferencias (temporada_id, registrada_por);

alter table public.transferencias enable row level security;
drop policy if exists leer_transferencias on public.transferencias;
create policy leer_transferencias on public.transferencias for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
revoke all on public.transferencias from public, anon, authenticated;
grant select on public.transferencias to authenticated;

-- Cualquier miembro, pero solo si paga o cobra él: un jugador lector también
-- marca lo que ha pagado. Bloquea la temporada como exigir_escritura.
create or replace function privado.exigir_parte(p_temporada uuid, p_de uuid, p_a uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_archivada timestamptz;
begin
    if privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    select archivada_el into v_archivada from public.temporadas where id = p_temporada for update;
    if v_archivada is not null then raise exception 'La temporada está archivada.'; end if;
    if auth.uid() is distinct from p_de and auth.uid() is distinct from p_a then
        raise exception 'Solo quien paga o quien cobra puede registrar este pago.' using errcode = '42501';
    end if;
end;
$$;
revoke all on function privado.exigir_parte(uuid, uuid, uuid) from public, anon, authenticated;

create or replace function privado.registrar_transferencia(
    p_temporada uuid, p_id uuid, p_de uuid, p_a uuid, p_importe_centimos bigint
) returns uuid language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_parte(p_temporada, p_de, p_a);
    -- Repetir el envío con el mismo id no duplica el pago.
    if exists (select 1 from public.transferencias where id = p_id and temporada_id = p_temporada
        and de_id = p_de and a_id = p_a and importe_centimos = p_importe_centimos) then
        return p_id;
    end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if p_de = p_a then raise exception 'Quien paga y quien cobra deben ser distintos.'; end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada and usuario_id in (p_de, p_a)) <> 2 then
        raise exception 'Quien paga y quien cobra deben ser miembros de la temporada.';
    end if;
    insert into public.transferencias(id, temporada_id, de_id, a_id, importe_centimos, registrada_por)
    values (p_id, p_temporada, p_de, p_a, p_importe_centimos, auth.uid());
    return p_id;
end;
$$;
revoke all on function privado.registrar_transferencia(uuid, uuid, uuid, uuid, bigint) from public, anon, authenticated;

create or replace function privado.deshacer_transferencia(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v public.transferencias%rowtype;
begin
    select * into v from public.transferencias where temporada_id = p_temporada and id = p_id;
    if not found then return; end if;
    perform privado.exigir_parte(p_temporada, v.de_id, v.a_id);
    delete from public.transferencias where temporada_id = p_temporada and id = p_id;
end;
$$;
revoke all on function privado.deshacer_transferencia(uuid, uuid) from public, anon, authenticated;

-- Se añaden columnas al final para poder reemplazar la vista; saldo_centimos
-- pasa a ser el pendiente.
create or replace view public.saldos with (security_invoker = true) as
with pagos as (
    select temporada_id, pagador_id, sum(importe_centimos) as pagado from public.gastos group by temporada_id, pagador_id
), partes as (
    select temporada_id, usuario_id, sum(importe_centimos) as asignado from public.repartos group by temporada_id, usuario_id
), enviado as (
    select temporada_id, de_id, sum(importe_centimos) as total from public.transferencias group by temporada_id, de_id
), recibido as (
    select temporada_id, a_id, sum(importe_centimos) as total from public.transferencias group by temporada_id, a_id
)
select m.temporada_id, m.usuario_id, coalesce(p.pagado,0) as pagado_centimos, coalesce(r.asignado,0) as asignado_centimos,
    coalesce(p.pagado,0) - coalesce(r.asignado,0) + coalesce(e.total,0) - coalesce(c.total,0) as saldo_centimos,
    coalesce(e.total,0) as enviado_centimos, coalesce(c.total,0) as recibido_centimos
from public.miembros m
left join pagos p on p.temporada_id = m.temporada_id and p.pagador_id = m.usuario_id
left join partes r on r.temporada_id = m.temporada_id and r.usuario_id = m.usuario_id
left join enviado e on e.temporada_id = m.temporada_id and e.de_id = m.usuario_id
left join recibido c on c.temporada_id = m.temporada_id and c.a_id = m.usuario_id;
revoke all on public.saldos from public, anon, authenticated;
grant select on public.saldos to authenticated;

create or replace function public.registrar_transferencia(p_temporada uuid, p_id uuid, p_de uuid, p_a uuid, p_importe_centimos bigint)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.registrar_transferencia(p_temporada, p_id, p_de, p_a, p_importe_centimos) $$;
create or replace function public.deshacer_transferencia(p_temporada uuid, p_id uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.deshacer_transferencia(p_temporada, p_id) $$;
revoke all on function public.registrar_transferencia(uuid, uuid, uuid, uuid, bigint), public.deshacer_transferencia(uuid, uuid)
    from public, anon, authenticated;
grant execute on function privado.registrar_transferencia(uuid, uuid, uuid, uuid, bigint), public.registrar_transferencia(uuid, uuid, uuid, uuid, bigint),
    privado.deshacer_transferencia(uuid, uuid), public.deshacer_transferencia(uuid, uuid) to authenticated;
