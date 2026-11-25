-- Todo el dinero pasa por el equipo. Ya no hay pagos entre compañeros: quien
-- debe por los gastos paga al equipo (un cobro «de saldo», como cualquier
-- cuota) y el equipo devuelve a quien le deben (una devolución desde la caja,
-- que confirma quien la recibe). El responsable puede cambiar el importe de un
-- cobro mientras esa persona no lo haya pagado.

-- 1. Sin pagos entre compañeros desde la app. Los que ya hubiera siguen en el
-- historial y en los saldos.
revoke execute on function public.registrar_pago(uuid, uuid, uuid, uuid, bigint, text),
    privado.registrar_pago(uuid, uuid, uuid, uuid, bigint, text) from authenticated;

-- 2. Cobros de saldo: sus pagos cuentan en el balance de gastos, así que los
-- ve todo el equipo, igual que el balance.
alter table public.cuotas add column if not exists de_saldo boolean not null default false;
alter policy leer_pagos on public.pagos
    using (privado.mi_rol(temporada_id) is not null
        and (a_id is not null or de_id = (select auth.uid()) or privado.mi_rol(temporada_id) = 'propietario'
            or exists (select 1 from public.cuotas q where q.id = cuota_id and q.de_saldo)));

-- 3. Devoluciones: una salida de la caja hacia un miembro, que cuenta en su
-- saldo cuando él la confirma.
alter table public.salidas_caja add column if not exists beneficiario_id uuid;
alter table public.salidas_caja add column if not exists confirmada_el timestamptz;
alter table public.salidas_caja add constraint salidas_beneficiario_fk
    foreign key (temporada_id, beneficiario_id) references public.miembros (temporada_id, usuario_id);
alter table public.salidas_caja add constraint salidas_confirmada_solo_devolucion
    check (confirmada_el is null or beneficiario_id is not null);
create index if not exists salidas_por_beneficiario on public.salidas_caja (temporada_id, beneficiario_id);

-- El saldo de gastos ya cuenta lo pagado al equipo por saldo y lo devuelto.
create or replace view public.saldos with (security_invoker = true) as
with pagado as (
    select temporada_id, pagador_id as usuario_id, sum(importe_centimos) as total from public.gastos group by 1, 2
), asignado as (
    select temporada_id, usuario_id, sum(importe_centimos) as total from public.repartos group by 1, 2
), enviado as (
    select p.temporada_id, p.de_id as usuario_id, sum(p.importe_centimos) as total from public.pagos p
    where p.estado = 'confirmado' and (p.a_id is not null
        or exists (select 1 from public.cuotas q where q.id = p.cuota_id and q.de_saldo))
    group by 1, 2
), recibido as (
    select temporada_id, a_id as usuario_id, sum(importe_centimos) as total from public.pagos
    where estado = 'confirmado' and a_id is not null group by 1, 2
    union all
    select temporada_id, beneficiario_id, sum(importe_centimos) from public.salidas_caja
    where beneficiario_id is not null and confirmada_el is not null and anulada_el is null group by 1, 2
), recibido_total as (
    select temporada_id, usuario_id, sum(total) as total from recibido group by 1, 2
)
select m.temporada_id, m.usuario_id, coalesce(p.total,0) as pagado_centimos, coalesce(r.total,0) as asignado_centimos,
    coalesce(p.total,0) - coalesce(r.total,0) + coalesce(e.total,0) - coalesce(c.total,0) as saldo_centimos,
    coalesce(e.total,0) as enviado_centimos, coalesce(c.total,0) as recibido_centimos
from public.miembros m
left join pagado p using (temporada_id, usuario_id)
left join asignado r using (temporada_id, usuario_id)
left join enviado e using (temporada_id, usuario_id)
left join recibido_total c using (temporada_id, usuario_id);

-- 4. Cobrar los saldos: un cobro con lo que debe cada uno, descontando lo que
-- ya se le pidió y aún no ha pagado. Solo el responsable.
create or replace function privado.deudas_de_saldo(p_temporada uuid)
returns table (usuario_id uuid, importe_centimos bigint)
language sql stable security definer set search_path = '' as $$
    select d.usuario_id, d.importe from (
        select s.usuario_id, -s.saldo_centimos - coalesce((select sum(c.importe_centimos)
            from public.cargos_cuota c join public.cuotas q on q.id = c.cuota_id
            where q.temporada_id = p_temporada and q.de_saldo and c.usuario_id = s.usuario_id
                and not exists (select 1 from public.pagos p where p.cuota_id = c.cuota_id
                    and p.de_id = c.usuario_id and p.estado = 'confirmado')), 0) as importe
        from public.saldos s where s.temporada_id = p_temporada
    ) d where d.importe > 0
$$;
revoke all on function privado.deudas_de_saldo(uuid) from public, anon, authenticated;

create or replace function privado.cobrar_saldos(p_temporada uuid, p_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.cuotas where id = p_id) then
        return (select count(*) from public.cargos_cuota where cuota_id = p_id);
    end if;
    if not exists (select 1 from privado.deudas_de_saldo(p_temporada)) then
        raise exception 'Nadie debe nada por los gastos.';
    end if;
    insert into public.cuotas(id, temporada_id, autor_id, concepto, de_saldo)
    values (p_id, p_temporada, auth.uid(), 'Saldo de gastos', true);
    insert into public.cargos_cuota(temporada_id, cuota_id, usuario_id, importe_centimos)
    select p_temporada, p_id, d.usuario_id, d.importe_centimos from privado.deudas_de_saldo(p_temporada) d;
    return (select count(*) from public.cargos_cuota where cuota_id = p_id);
end;
$$;
revoke all on function privado.cobrar_saldos(uuid, uuid) from public, anon, authenticated;

-- 5. Devolver a quien le deben, desde la caja. Nunca más de lo que se le debe
-- ni de lo que hay en caja.
create or replace function privado.devolver(p_temporada uuid, p_id uuid, p_usuario uuid, p_importe_centimos bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_caja record;
    v_debe bigint;
    v_nombre text;
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.salidas_caja where id = p_id) then
        if exists (select 1 from public.salidas_caja where id = p_id and temporada_id = p_temporada) then return; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    select s.saldo_centimos - coalesce((select sum(x.importe_centimos) from public.salidas_caja x
        where x.temporada_id = p_temporada and x.beneficiario_id = p_usuario
            and x.confirmada_el is null and x.anulada_el is null), 0)
    into v_debe from public.saldos s where s.temporada_id = p_temporada and s.usuario_id = p_usuario;
    if p_importe_centimos is null or p_importe_centimos <= 0 or p_importe_centimos > coalesce(v_debe, 0) then
        raise exception 'No se le puede devolver más de lo que se le debe.';
    end if;
    select * into v_caja from privado.resumen_caja(p_temporada);
    if p_importe_centimos > v_caja.ingresos_centimos - v_caja.salidas_centimos then
        raise exception 'No hay tanto dinero en la caja.';
    end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    insert into public.salidas_caja(id, temporada_id, autor_id, concepto, importe_centimos, fecha, categoria, beneficiario_id)
    values (p_id, p_temporada, auth.uid(), 'Devolución a ' || v_nombre, p_importe_centimos, current_date, 'otros', p_usuario);
end;
$$;
revoke all on function privado.devolver(uuid, uuid, uuid, bigint) from public, anon, authenticated;

-- 6. Quien recibe la devolución la confirma o dice que no le ha llegado.
create or replace function privado.responder_devolucion(p_temporada uuid, p_id uuid, p_recibida boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_salida public.salidas_caja;
begin
    perform privado.exigir_miembro(p_temporada);
    select * into v_salida from public.salidas_caja where id = p_id and temporada_id = p_temporada for update;
    if not found or v_salida.beneficiario_id is null then raise exception 'La devolución ya no existe.'; end if;
    if v_salida.beneficiario_id <> auth.uid() then
        raise exception 'Solo quien la recibe puede confirmarla.' using errcode = '42501';
    end if;
    if v_salida.anulada_el is not null or v_salida.confirmada_el is not null then return; end if;
    if p_recibida then
        update public.salidas_caja set confirmada_el = now() where id = p_id;
    else
        update public.salidas_caja set anulada_el = now() where id = p_id;
    end if;
end;
$$;
revoke all on function privado.responder_devolucion(uuid, uuid, boolean) from public, anon, authenticated;

-- 7. Cambiar lo que se le pide a una persona en un cobro, mientras no lo haya
-- pagado (ni tenga un pago esperando).
create or replace function privado.editar_cargo(p_temporada uuid, p_cuota uuid, p_usuario uuid, p_importe_centimos bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if exists (select 1 from public.pagos where cuota_id = p_cuota and de_id = p_usuario
        and estado in ('pendiente','confirmado')) then
        raise exception 'Esta cuota ya está pagada o pendiente de confirmar.';
    end if;
    update public.cargos_cuota set importe_centimos = p_importe_centimos
    where temporada_id = p_temporada and cuota_id = p_cuota and usuario_id = p_usuario;
    if not found then raise exception 'La cuota ya no existe.'; end if;
end;
$$;
revoke all on function privado.editar_cargo(uuid, uuid, uuid, bigint) from public, anon, authenticated;

-- Una devolución confirmada o rechazada ya no la anula el responsable.
create or replace function privado.anular_salida(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.salidas_caja where temporada_id = p_temporada and id = p_id
        and confirmada_el is not null) then
        raise exception 'Esa devolución ya está confirmada.';
    end if;
    update public.salidas_caja set anulada_el = coalesce(anulada_el, now())
    where temporada_id = p_temporada and id = p_id;
    if not found then raise exception 'El gasto ya no existe.'; end if;
end;
$$;

create or replace function public.cobrar_saldos(p_temporada uuid, p_id uuid)
returns integer language sql security invoker set search_path = '' as $$
    select privado.cobrar_saldos(p_temporada, p_id)
$$;
create or replace function public.devolver(p_temporada uuid, p_id uuid, p_usuario uuid, p_importe_centimos bigint)
returns void language sql security invoker set search_path = '' as $$
    select privado.devolver(p_temporada, p_id, p_usuario, p_importe_centimos)
$$;
create or replace function public.responder_devolucion(p_temporada uuid, p_id uuid, p_recibida boolean)
returns void language sql security invoker set search_path = '' as $$
    select privado.responder_devolucion(p_temporada, p_id, p_recibida)
$$;
create or replace function public.editar_cargo(p_temporada uuid, p_cuota uuid, p_usuario uuid, p_importe_centimos bigint)
returns void language sql security invoker set search_path = '' as $$
    select privado.editar_cargo(p_temporada, p_cuota, p_usuario, p_importe_centimos)
$$;
revoke all on function public.cobrar_saldos(uuid, uuid), public.devolver(uuid, uuid, uuid, bigint),
    public.responder_devolucion(uuid, uuid, boolean), public.editar_cargo(uuid, uuid, uuid, bigint)
    from public, anon, authenticated;
grant execute on function privado.cobrar_saldos(uuid, uuid), public.cobrar_saldos(uuid, uuid),
    privado.devolver(uuid, uuid, uuid, bigint), public.devolver(uuid, uuid, uuid, bigint),
    privado.responder_devolucion(uuid, uuid, boolean), public.responder_devolucion(uuid, uuid, boolean),
    privado.editar_cargo(uuid, uuid, uuid, bigint), public.editar_cargo(uuid, uuid, uuid, bigint) to authenticated;

create trigger notificar_tesoreria after insert or update or delete on public.cargos_cuota
    for each row execute function privado.notificar_tesoreria();
