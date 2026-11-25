-- Caja del equipo. Las cuotas son deuda con el equipo y se pagan a la caja con
-- un pago por cargo, siempre por su importe exacto. Quien debe la cuota lo
-- declara (pendiente) y el responsable lo confirma; el responsable también
-- puede apuntar lo que ha cobrado. Los pagos a la caja no tocan los saldos
-- entre compañeros.

alter table public.cuotas add column if not exists fecha_limite date;

alter table public.pagos alter column a_id drop not null;
alter table public.pagos add column if not exists cuota_id uuid;
alter table public.pagos drop constraint if exists pagos_caja_con_cuota;
alter table public.pagos add constraint pagos_caja_con_cuota check ((a_id is null) = (cuota_id is not null));
alter table public.pagos drop constraint if exists pagos_tarjeta_solo_caja;
alter table public.pagos add constraint pagos_tarjeta_solo_caja check (metodo <> 'tarjeta' or a_id is null);
alter table public.pagos drop constraint if exists pagos_cargo_fk;
alter table public.pagos add constraint pagos_cargo_fk foreign key (cuota_id, de_id)
    references public.cargos_cuota (cuota_id, usuario_id) on delete cascade;
create index if not exists pagos_por_cargo on public.pagos (cuota_id, de_id);
-- Un cargo se paga una sola vez: como mucho un pago pendiente o confirmado.
create unique index if not exists un_pago_activo_por_cargo on public.pagos (cuota_id, de_id)
    where estado in ('pendiente','confirmado');

-- Las cuotas marcadas a mano pasan a ser pagos confirmados por el responsable.
insert into public.pagos (id, temporada_id, de_id, a_id, cuota_id, importe_centimos, metodo, estado,
    registrado_por, registrado_el, resuelto_por, resuelto_el)
select gen_random_uuid(), c.temporada_id, c.usuario_id, null, c.cuota_id, c.importe_centimos, 'efectivo', 'confirmado',
    q.autor_id, c.pagado_el, q.autor_id, c.pagado_el
from public.cargos_cuota c join public.cuotas q on q.id = c.cuota_id
where c.pagado_el is not null;
alter table public.cargos_cuota drop column if exists pagado_el;

-- Los pagos a la caja los ven quien paga y el responsable; los de entre
-- compañeros, todo el equipo.
drop policy if exists leer_pagos on public.pagos;
create policy leer_pagos on public.pagos for select to authenticated
    using (privado.mi_rol(temporada_id) is not null
        and (a_id is not null or de_id = (select auth.uid()) or privado.mi_rol(temporada_id) = 'propietario'));

create or replace view public.saldos with (security_invoker = true) as
with pagado as (
    select temporada_id, pagador_id as usuario_id, sum(importe_centimos) as total from public.gastos group by 1, 2
), asignado as (
    select temporada_id, usuario_id, sum(importe_centimos) as total from public.repartos group by 1, 2
), enviado as (
    select temporada_id, de_id as usuario_id, sum(importe_centimos) as total from public.pagos
    where estado = 'confirmado' and a_id is not null group by 1, 2
), recibido as (
    select temporada_id, a_id as usuario_id, sum(importe_centimos) as total from public.pagos
    where estado = 'confirmado' and a_id is not null group by 1, 2
)
select m.temporada_id, m.usuario_id, coalesce(p.total,0) as pagado_centimos, coalesce(r.total,0) as asignado_centimos,
    coalesce(p.total,0) - coalesce(r.total,0) + coalesce(e.total,0) - coalesce(c.total,0) as saldo_centimos,
    coalesce(e.total,0) as enviado_centimos, coalesce(c.total,0) as recibido_centimos
from public.miembros m
left join pagado p using (temporada_id, usuario_id)
left join asignado r using (temporada_id, usuario_id)
left join enviado e using (temporada_id, usuario_id)
left join recibido c using (temporada_id, usuario_id);

create or replace function privado.saldo_efectivo(p_temporada uuid, p_usuario uuid)
returns bigint language sql stable security definer set search_path = '' as $$
    select coalesce((select saldo_centimos from public.saldos where temporada_id = p_temporada and usuario_id = p_usuario), 0)
        + coalesce((select sum(importe_centimos) from public.pagos where temporada_id = p_temporada
            and de_id = p_usuario and a_id is not null and estado = 'pendiente'), 0)
        - coalesce((select sum(importe_centimos) from public.pagos where temporada_id = p_temporada
            and a_id = p_usuario and estado = 'pendiente'), 0)
$$;

-- En los pagos a la caja, quien recibe es el responsable.
create or replace function privado.resolver_pago(p_temporada uuid, p_id uuid, p_accion text)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
    v_receptor boolean;
    v_destino text := (jsonb_build_object('confirmar','confirmado','rechazar','rechazado',
        'cancelar','cancelado','anular','anulado') ->> p_accion);
    v_desde text := 'pendiente';
    v_rol text;
begin
    if v_destino is null then raise exception 'Acción no válida.'; end if;
    if p_accion = 'anular' then v_desde := 'confirmado'; end if;
    v_rol := privado.exigir_miembro(p_temporada);
    select * into v_pago from public.pagos where id = p_id and temporada_id = p_temporada;
    if not found then raise exception 'El pago ya no existe.'; end if;
    if v_pago.estado = v_destino then return; end if;
    v_receptor := coalesce(v_pago.a_id = auth.uid(), v_rol = 'propietario');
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

drop function if exists public.crear_cuota(uuid, uuid, text, uuid[], bigint);
drop function if exists privado.crear_cuota(uuid, uuid, text, uuid[], bigint);
drop function if exists public.marcar_cuota(uuid, uuid, uuid, boolean);
drop function if exists privado.marcar_cuota(uuid, uuid, uuid, boolean);

-- Importe por persona (p_importes en el mismo orden que p_usuarios) y fecha
-- límite opcional.
create or replace function privado.crear_cuota(
    p_temporada uuid, p_id uuid, p_concepto text, p_usuarios uuid[], p_importes bigint[], p_fecha_limite date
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
    if coalesce(v_cantidad, 0) = 0 or array_ndims(p_usuarios) <> 1 then
        raise exception 'Elige al menos un miembro.';
    end if;
    if array_ndims(p_importes) is distinct from 1 or cardinality(p_importes) <> v_cantidad
        or exists (select 1 from unnest(p_importes) importe where importe is null or importe <= 0) then
        raise exception 'El importe debe ser positivo.';
    end if;
    if p_fecha_limite < current_date then raise exception 'La fecha límite ya ha pasado.'; end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada
        and usuario_id = any(p_usuarios)) <> v_cantidad then
        raise exception 'La cuota debe ir a miembros distintos de esta temporada.';
    end if;
    insert into public.cuotas(id, temporada_id, autor_id, concepto, fecha_limite)
    values (p_id, p_temporada, auth.uid(), btrim(p_concepto), p_fecha_limite);
    insert into public.cargos_cuota(temporada_id, cuota_id, usuario_id, importe_centimos)
    select p_temporada, p_id, persona, importe from unnest(p_usuarios, p_importes) as lista(persona, importe);
    return p_id;
end;
$$;
revoke all on function privado.crear_cuota(uuid, uuid, text, uuid[], bigint[], date) from public, anon, authenticated;

-- Se borra solo si nadie la ha pagado ni está pagándola.
create or replace function privado.eliminar_cuota(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.pagos where temporada_id = p_temporada and cuota_id = p_id
        and estado in ('pendiente','confirmado','anulado')) then
        raise exception 'Esta cuota ya tiene pagos; no se puede borrar.';
    end if;
    delete from public.cuotas where temporada_id = p_temporada and id = p_id;
end;
$$;

-- Pagar el cargo de una cuota a la caja. Lo declara quien la debe (queda
-- pendiente hasta que el responsable lo confirme) o lo apunta el responsable
-- al cobrarlo (confirmado). El importe lo pone el servidor: el del cargo.
create or replace function privado.pagar_cuota(
    p_temporada uuid, p_id uuid, p_cuota uuid, p_usuario uuid, p_metodo text
) returns text language plpgsql security definer set search_path = '' as $$
declare
    v_rol text;
    v_previo public.pagos;
    v_importe bigint;
    v_estado text := 'pendiente';
begin
    v_rol := privado.exigir_miembro(p_temporada);
    select * into v_previo from public.pagos where id = p_id;
    if found then
        if v_previo.registrado_por = auth.uid() and v_previo.temporada_id = p_temporada then return v_previo.estado; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if auth.uid() <> p_usuario and v_rol <> 'propietario' then
        raise exception 'Solo quien debe la cuota o el responsable pueden apuntar su pago.' using errcode = '42501';
    end if;
    if p_metodo is null or p_metodo not in ('bizum','efectivo','transferencia') then
        raise exception 'Elige cómo se ha pagado.';
    end if;
    select importe_centimos into v_importe from public.cargos_cuota
    where temporada_id = p_temporada and cuota_id = p_cuota and usuario_id = p_usuario;
    if not found then raise exception 'La cuota ya no existe.'; end if;
    if exists (select 1 from public.pagos where cuota_id = p_cuota and de_id = p_usuario
        and estado in ('pendiente','confirmado')) then
        raise exception 'Esta cuota ya está pagada o pendiente de confirmar.';
    end if;
    if v_rol = 'propietario' then v_estado := 'confirmado'; end if;
    insert into public.pagos(id, temporada_id, de_id, a_id, cuota_id, importe_centimos, metodo, estado,
        registrado_por, resuelto_por, resuelto_el)
    values (p_id, p_temporada, p_usuario, null, p_cuota, v_importe, p_metodo, v_estado, auth.uid(),
        case when v_estado = 'confirmado' then auth.uid() end, case when v_estado = 'confirmado' then now() end);
    return v_estado;
end;
$$;
revoke all on function privado.pagar_cuota(uuid, uuid, uuid, uuid, text) from public, anon, authenticated;

-- El dinero de la caja: lo cobrado (pagos confirmados a la caja) y lo que
-- falta por cobrar de las cuotas. Lo ve todo el equipo, solo en total.
create or replace function privado.estado_caja(p_temporada uuid)
returns table (ingresos_centimos bigint, por_cobrar_centimos bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
    if privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    return query select
        coalesce((select sum(p.importe_centimos) from public.pagos p
            where p.temporada_id = p_temporada and p.a_id is null and p.estado = 'confirmado'), 0)::bigint,
        coalesce((select sum(c.importe_centimos) from public.cargos_cuota c
            where c.temporada_id = p_temporada and not exists (select 1 from public.pagos p
                where p.cuota_id = c.cuota_id and p.de_id = c.usuario_id and p.estado = 'confirmado')), 0)::bigint;
end;
$$;
revoke all on function privado.estado_caja(uuid) from public, anon, authenticated;

create or replace function public.crear_cuota(
    p_temporada uuid, p_id uuid, p_concepto text, p_usuarios uuid[], p_importes bigint[], p_fecha_limite date
) returns uuid language sql security invoker set search_path = '' as $$
    select privado.crear_cuota(p_temporada, p_id, p_concepto, p_usuarios, p_importes, p_fecha_limite)
$$;
create or replace function public.pagar_cuota(p_temporada uuid, p_id uuid, p_cuota uuid, p_usuario uuid, p_metodo text)
returns text language sql security invoker set search_path = '' as $$
    select privado.pagar_cuota(p_temporada, p_id, p_cuota, p_usuario, p_metodo)
$$;
create or replace function public.estado_caja(p_temporada uuid)
returns table (ingresos_centimos bigint, por_cobrar_centimos bigint)
language sql stable security invoker set search_path = '' as $$
    select * from privado.estado_caja(p_temporada)
$$;
revoke all on function public.crear_cuota(uuid, uuid, text, uuid[], bigint[], date),
    public.pagar_cuota(uuid, uuid, uuid, uuid, text), public.estado_caja(uuid) from public, anon, authenticated;
grant execute on function privado.crear_cuota(uuid, uuid, text, uuid[], bigint[], date),
    public.crear_cuota(uuid, uuid, text, uuid[], bigint[], date),
    privado.pagar_cuota(uuid, uuid, uuid, uuid, text), public.pagar_cuota(uuid, uuid, uuid, uuid, text),
    privado.estado_caja(uuid), public.estado_caja(uuid) to authenticated;

drop trigger if exists notificar_tesoreria on public.cuotas;
create trigger notificar_tesoreria after insert or update or delete on public.cuotas
    for each row execute function privado.notificar_tesoreria();
