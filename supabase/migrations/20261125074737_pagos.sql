-- Pagos entre compañeros con estado. Quien paga lo declara (pendiente) y solo
-- quien recibe el dinero lo confirma; quien recibe también puede apuntarlo ya
-- confirmado. Un pago confirmado no se borra: se anula y queda en el historial.
-- Se paga lo justo: cada pago es exactamente lo que toca, nunca más ni menos.
-- Sustituye a public.transferencias, que nadie podía escribir y está vacía.

drop view if exists public.saldos;
drop table if exists public.transferencias;

create table if not exists public.pagos (
    id uuid primary key,
    temporada_id uuid not null,
    de_id uuid not null,
    a_id uuid not null,
    importe_centimos bigint not null check (importe_centimos > 0),
    metodo text not null check (metodo in ('bizum','efectivo','transferencia','tarjeta')),
    estado text not null default 'pendiente'
        check (estado in ('pendiente','confirmado','rechazado','cancelado','anulado')),
    registrado_por uuid not null,
    registrado_el timestamptz not null default now(),
    resuelto_por uuid,
    resuelto_el timestamptz,
    check (de_id <> a_id),
    check ((resuelto_el is null) = (estado = 'pendiente')),
    foreign key (temporada_id, de_id) references public.miembros (temporada_id, usuario_id),
    foreign key (temporada_id, a_id) references public.miembros (temporada_id, usuario_id),
    foreign key (temporada_id, registrado_por) references public.miembros (temporada_id, usuario_id),
    foreign key (temporada_id, resuelto_por) references public.miembros (temporada_id, usuario_id)
);
create index if not exists pagos_por_temporada on public.pagos (temporada_id, registrado_el);
create index if not exists pagos_por_pagador on public.pagos (temporada_id, de_id);
create index if not exists pagos_por_receptor on public.pagos (temporada_id, a_id);
create index if not exists pagos_por_autor on public.pagos (temporada_id, registrado_por);
create index if not exists pagos_por_resolutor on public.pagos (temporada_id, resuelto_por);

alter table public.pagos enable row level security;
drop policy if exists leer_pagos on public.pagos;
create policy leer_pagos on public.pagos for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
revoke all on public.pagos from public, anon, authenticated;
grant select on public.pagos to authenticated;

-- Saldo entre compañeros: pagado − asignado + enviado − recibido, solo con
-- pagos confirmados. Agregar cada lado antes de unir evita multiplicar filas.
create view public.saldos with (security_invoker = true) as
with pagado as (
    select temporada_id, pagador_id as usuario_id, sum(importe_centimos) as total from public.gastos group by 1, 2
), asignado as (
    select temporada_id, usuario_id, sum(importe_centimos) as total from public.repartos group by 1, 2
), enviado as (
    select temporada_id, de_id as usuario_id, sum(importe_centimos) as total from public.pagos
    where estado = 'confirmado' group by 1, 2
), recibido as (
    select temporada_id, a_id as usuario_id, sum(importe_centimos) as total from public.pagos
    where estado = 'confirmado' group by 1, 2
)
select m.temporada_id, m.usuario_id, coalesce(p.total,0) as pagado_centimos, coalesce(r.total,0) as asignado_centimos,
    coalesce(p.total,0) - coalesce(r.total,0) + coalesce(e.total,0) - coalesce(c.total,0) as saldo_centimos,
    coalesce(e.total,0) as enviado_centimos, coalesce(c.total,0) as recibido_centimos
from public.miembros m
left join pagado p using (temporada_id, usuario_id)
left join asignado r using (temporada_id, usuario_id)
left join enviado e using (temporada_id, usuario_id)
left join recibido c using (temporada_id, usuario_id);
revoke all on public.saldos from public, anon, authenticated;
grant select on public.saldos to authenticated;

-- Cualquier miembro (también un jugador lector) puede pagar o cobrar lo suyo.
-- Toma el mismo bloqueo que exigir_escritura, así que ordena los pagos de una
-- temporada y dos envíos a la vez no pueden pagar la misma deuda.
create or replace function privado.exigir_miembro(p_temporada uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
    v_archivada timestamptz;
    v_rol text := privado.mi_rol(p_temporada);
begin
    if v_rol is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    select archivada_el into v_archivada from public.temporadas where id = p_temporada for update;
    if v_archivada is not null then raise exception 'La temporada está archivada.'; end if;
    return v_rol;
end;
$$;
revoke all on function privado.exigir_miembro(uuid) from public, anon, authenticated;

-- Lo que [p_usuario] tiene en juego contando también los pagos pendientes:
-- positivo, aún debe recibir; negativo, aún debe aportar.
create or replace function privado.saldo_efectivo(p_temporada uuid, p_usuario uuid)
returns bigint language sql stable security definer set search_path = '' as $$
    select coalesce((select saldo_centimos from public.saldos where temporada_id = p_temporada and usuario_id = p_usuario), 0)
        + coalesce((select sum(importe_centimos) from public.pagos where temporada_id = p_temporada
            and de_id = p_usuario and estado = 'pendiente'), 0)
        - coalesce((select sum(importe_centimos) from public.pagos where temporada_id = p_temporada
            and a_id = p_usuario and estado = 'pendiente'), 0)
$$;
revoke all on function privado.saldo_efectivo(uuid, uuid) from public, anon, authenticated;

-- Quien paga lo declara (queda pendiente) o quien recibe lo apunta (confirmado).
-- El importe tiene que ser exactamente lo que toca entre los dos: lo menor entre
-- lo que aún debe uno y lo que aún debe recibir el otro.
create or replace function privado.registrar_pago(
    p_temporada uuid, p_id uuid, p_de uuid, p_a uuid, p_importe_centimos bigint, p_metodo text
) returns text language plpgsql security definer set search_path = '' as $$
declare
    v_previo public.pagos;
    v_justo bigint;
begin
    perform privado.exigir_miembro(p_temporada);
    select * into v_previo from public.pagos where id = p_id;
    if found then
        if v_previo.registrado_por = auth.uid() and v_previo.temporada_id = p_temporada then return v_previo.estado; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if auth.uid() not in (p_de, p_a) then
        raise exception 'Solo quien paga o quien cobra puede apuntar un pago.' using errcode = '42501';
    end if;
    if p_de = p_a then raise exception 'Elige a otra persona.'; end if;
    if p_metodo is null or p_metodo not in ('bizum','efectivo','transferencia') then
        raise exception 'Elige cómo se ha pagado.';
    end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada and usuario_id in (p_de, p_a)) <> 2 then
        raise exception 'Las dos personas deben ser de esta temporada.';
    end if;
    v_justo := least(-privado.saldo_efectivo(p_temporada, p_de), privado.saldo_efectivo(p_temporada, p_a));
    if v_justo <= 0 then raise exception 'No hay nada que pagar entre estas dos personas.'; end if;
    if p_importe_centimos is distinct from v_justo then
        raise exception 'El importe debe ser exactamente lo pendiente.';
    end if;
    insert into public.pagos(id, temporada_id, de_id, a_id, importe_centimos, metodo, estado,
        registrado_por, resuelto_por, resuelto_el)
    values (p_id, p_temporada, p_de, p_a, p_importe_centimos, p_metodo,
        case when auth.uid() = p_a then 'confirmado' else 'pendiente' end, auth.uid(),
        case when auth.uid() = p_a then auth.uid() end, case when auth.uid() = p_a then now() end);
    return case when auth.uid() = p_a then 'confirmado' else 'pendiente' end;
end;
$$;
revoke all on function privado.registrar_pago(uuid, uuid, uuid, uuid, bigint, text) from public, anon, authenticated;

-- confirmar / rechazar: quien recibe, sobre un pago pendiente.
-- cancelar: quien lo declaró, mientras siga pendiente.
-- anular: quien recibe, sobre un pago confirmado (se equivocó al apuntarlo).
-- Repetir la misma acción no cambia nada.
create or replace function privado.resolver_pago(p_temporada uuid, p_id uuid, p_accion text)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
    v_receptor boolean;
    v_destino text := (jsonb_build_object('confirmar','confirmado','rechazar','rechazado',
        'cancelar','cancelado','anular','anulado') ->> p_accion);
    v_desde text := 'pendiente';
begin
    if v_destino is null then raise exception 'Acción no válida.'; end if;
    if p_accion = 'anular' then v_desde := 'confirmado'; end if;
    perform privado.exigir_miembro(p_temporada);
    select * into v_pago from public.pagos where id = p_id and temporada_id = p_temporada;
    if not found then raise exception 'El pago ya no existe.'; end if;
    if v_pago.estado = v_destino then return; end if;
    v_receptor := v_pago.a_id = auth.uid();
    if v_pago.metodo = 'tarjeta' then
        raise exception 'Los pagos con tarjeta los confirma Stripe.';
    end if;
    if (p_accion in ('confirmar','rechazar','anular') and not v_receptor)
        or (p_accion = 'cancelar' and v_pago.registrado_por <> auth.uid()) then
        raise exception 'No puedes cambiar este pago.' using errcode = '42501';
    end if;
    if v_pago.estado <> v_desde then
        raise exception 'Este pago ya está %.', v_pago.estado;
    end if;
    update public.pagos set estado = v_destino, resuelto_por = auth.uid(), resuelto_el = now() where id = p_id;
end;
$$;
revoke all on function privado.resolver_pago(uuid, uuid, text) from public, anon, authenticated;

create or replace function public.registrar_pago(
    p_temporada uuid, p_id uuid, p_de uuid, p_a uuid, p_importe_centimos bigint, p_metodo text
) returns text language sql security invoker set search_path = '' as $$
    select privado.registrar_pago(p_temporada, p_id, p_de, p_a, p_importe_centimos, p_metodo)
$$;
create or replace function public.resolver_pago(p_temporada uuid, p_id uuid, p_accion text)
returns void language sql security invoker set search_path = '' as $$
    select privado.resolver_pago(p_temporada, p_id, p_accion)
$$;
revoke all on function public.registrar_pago(uuid, uuid, uuid, uuid, bigint, text), public.resolver_pago(uuid, uuid, text)
    from public, anon, authenticated;
grant execute on function privado.registrar_pago(uuid, uuid, uuid, uuid, bigint, text), public.registrar_pago(uuid, uuid, uuid, uuid, bigint, text),
    privado.resolver_pago(uuid, uuid, text), public.resolver_pago(uuid, uuid, text) to authenticated;

-- Realtime de la tesorería, igual que la agenda: un número que sube en la fila
-- de la temporada con cada cambio de pagos.
alter table public.temporadas add column if not exists revision_tesoreria bigint not null default 0;
create or replace function privado.notificar_tesoreria()
returns trigger language plpgsql set search_path = '' as $$
begin
    update public.temporadas set revision_tesoreria = revision_tesoreria + 1
    where id = case when tg_op = 'DELETE' then old.temporada_id else new.temporada_id end;
    return null;
end;
$$;
revoke all on function privado.notificar_tesoreria() from public, anon, authenticated;
drop trigger if exists notificar_tesoreria on public.pagos;
create trigger notificar_tesoreria after insert or update or delete on public.pagos
    for each row execute function privado.notificar_tesoreria();
drop trigger if exists notificar_tesoreria on public.gastos;
create trigger notificar_tesoreria after insert or update or delete on public.gastos
    for each row execute function privado.notificar_tesoreria();
