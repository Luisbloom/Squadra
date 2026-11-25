-- Gastos pagados con la caja del equipo (el árbitro, la inscripción…). Solo el
-- responsable, nunca por encima de lo que hay en caja. No se borran: se anulan.
-- No tocan los saldos entre compañeros.
create table if not exists public.salidas_caja (
    id uuid primary key,
    temporada_id uuid not null,
    autor_id uuid not null,
    concepto text not null check (btrim(concepto) <> ''),
    importe_centimos bigint not null check (importe_centimos > 0),
    fecha date not null,
    categoria text not null check (categoria in
        ('alquiler_pista','inscripcion','arbitraje','equipaciones','balones','transporte','otros')),
    creada_el timestamptz not null default now(),
    anulada_el timestamptz,
    foreign key (temporada_id, autor_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists salidas_por_temporada on public.salidas_caja (temporada_id, fecha);
create index if not exists salidas_por_autor on public.salidas_caja (temporada_id, autor_id);

alter table public.salidas_caja enable row level security;
create policy leer_salidas_caja on public.salidas_caja for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
revoke all on public.salidas_caja from public, anon, authenticated;
grant select on public.salidas_caja to authenticated;

-- Sustituye a estado_caja, que no tenía las salidas (cambiar sus columnas
-- obligaría a borrarla; se retira más adelante).
create or replace function privado.resumen_caja(p_temporada uuid)
returns table (ingresos_centimos bigint, salidas_centimos bigint, por_cobrar_centimos bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
    if privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    return query select
        coalesce((select sum(p.importe_centimos) from public.pagos p
            where p.temporada_id = p_temporada and p.a_id is null and p.estado = 'confirmado'), 0)::bigint,
        coalesce((select sum(s.importe_centimos) from public.salidas_caja s
            where s.temporada_id = p_temporada and s.anulada_el is null), 0)::bigint,
        coalesce((select sum(c.importe_centimos) from public.cargos_cuota c
            where c.temporada_id = p_temporada and not exists (select 1 from public.pagos p
                where p.cuota_id = c.cuota_id and p.de_id = c.usuario_id and p.estado = 'confirmado')), 0)::bigint;
end;
$$;
revoke all on function privado.resumen_caja(uuid) from public, anon, authenticated;

create or replace function privado.pagar_con_caja(
    p_temporada uuid, p_id uuid, p_concepto text, p_importe_centimos bigint, p_fecha date, p_categoria text
) returns void language plpgsql security definer set search_path = '' as $$
declare
    v_caja record;
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.salidas_caja where id = p_id) then
        if exists (select 1 from public.salidas_caja where id = p_id and temporada_id = p_temporada) then return; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if btrim(coalesce(p_concepto, '')) = '' then raise exception 'Escribe el concepto del gasto.'; end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if p_fecha is null then raise exception 'Indica la fecha.'; end if;
    -- exigir_escritura ya bloquea la temporada: dos salidas a la vez no pueden
    -- dejar la caja en negativo.
    select * into v_caja from privado.resumen_caja(p_temporada);
    if p_importe_centimos > v_caja.ingresos_centimos - v_caja.salidas_centimos then
        raise exception 'No hay tanto dinero en la caja.';
    end if;
    insert into public.salidas_caja(id, temporada_id, autor_id, concepto, importe_centimos, fecha, categoria)
    values (p_id, p_temporada, auth.uid(), btrim(p_concepto), p_importe_centimos, p_fecha, p_categoria);
end;
$$;
revoke all on function privado.pagar_con_caja(uuid, uuid, text, bigint, date, text) from public, anon, authenticated;

create or replace function privado.anular_salida(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    update public.salidas_caja set anulada_el = coalesce(anulada_el, now())
    where temporada_id = p_temporada and id = p_id;
    if not found then raise exception 'El gasto ya no existe.'; end if;
end;
$$;
revoke all on function privado.anular_salida(uuid, uuid) from public, anon, authenticated;

create or replace function public.resumen_caja(p_temporada uuid)
returns table (ingresos_centimos bigint, salidas_centimos bigint, por_cobrar_centimos bigint)
language sql stable security invoker set search_path = '' as $$
    select * from privado.resumen_caja(p_temporada)
$$;
create or replace function public.pagar_con_caja(
    p_temporada uuid, p_id uuid, p_concepto text, p_importe_centimos bigint, p_fecha date, p_categoria text
) returns void language sql security invoker set search_path = '' as $$
    select privado.pagar_con_caja(p_temporada, p_id, p_concepto, p_importe_centimos, p_fecha, p_categoria)
$$;
create or replace function public.anular_salida(p_temporada uuid, p_id uuid)
returns void language sql security invoker set search_path = '' as $$
    select privado.anular_salida(p_temporada, p_id)
$$;
revoke all on function public.resumen_caja(uuid), public.pagar_con_caja(uuid, uuid, text, bigint, date, text),
    public.anular_salida(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.resumen_caja(uuid), public.resumen_caja(uuid),
    privado.pagar_con_caja(uuid, uuid, text, bigint, date, text), public.pagar_con_caja(uuid, uuid, text, bigint, date, text),
    privado.anular_salida(uuid, uuid), public.anular_salida(uuid, uuid) to authenticated;

create trigger notificar_tesoreria after insert or update or delete on public.salidas_caja
    for each row execute function privado.notificar_tesoreria();
