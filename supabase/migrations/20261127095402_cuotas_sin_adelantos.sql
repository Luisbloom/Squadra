-- Los gastos y repartos anteriores siguen siendo legibles y sus saldos se
-- pueden liquidar. La aplicación registra los gastos nuevos en salidas_caja.
drop function public.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]);
drop function privado.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]);
drop function public.eliminar_gasto(uuid, uuid);
drop function privado.eliminar_gasto(uuid, uuid);

-- Un cargo de saldo histórico ya tiene un importe calculado. Modificarlo
-- permitiría cobrar al miembro más de lo que debe por aquellos gastos.
create function privado.conservar_importe_de_saldo() returns trigger
language plpgsql set search_path = '' as $$
begin
    if exists (select 1 from public.cuotas where id = old.cuota_id and de_saldo) then
        raise exception 'El importe de un saldo histórico lo calcula el equipo a partir de sus gastos.';
    end if;
    return new;
end;
$$;
revoke all on function privado.conservar_importe_de_saldo() from public, anon, authenticated;
create trigger conservar_importe_de_saldo before update of importe_centimos on public.cargos_cuota
    for each row when (old.importe_centimos is distinct from new.importe_centimos)
    execute function privado.conservar_importe_de_saldo();

-- Los contratos de pago exigen los céntimos que el usuario vio. Todas las
-- operaciones de cuota toman el mismo bloqueo de temporada antes de leerlos.
drop function public.pagar_cuota(uuid, uuid, uuid, uuid, text);
drop function privado.pagar_cuota(uuid, uuid, uuid, uuid, text);
create function privado.pagar_cuota(
    p_temporada uuid, p_id uuid, p_cuota uuid, p_usuario uuid, p_metodo text, p_importe_esperado bigint
) returns text language plpgsql security definer set search_path = '' as $$
declare
    v_rol text := privado.exigir_miembro(p_temporada);
    v_previo public.pagos;
    v_importe bigint;
    v_estado text := 'pendiente';
begin
    if auth.uid() <> p_usuario and v_rol <> 'propietario' then
        raise exception 'Solo quien debe la cuota o el responsable pueden apuntar su pago.' using errcode = '42501';
    end if;
    select c.importe_centimos into v_importe from public.cargos_cuota c
    where c.temporada_id = p_temporada and c.cuota_id = p_cuota and c.usuario_id = p_usuario;
    if not found then raise exception 'La cuota ya no existe.'; end if;
    if v_importe is distinct from p_importe_esperado then
        raise exception 'El importe de la cuota ha cambiado. Revisa el cobro antes de pagar.';
    end if;
    if p_metodo is null or p_metodo not in ('bizum','efectivo','transferencia') then
        raise exception 'Elige cómo se ha pagado.';
    end if;
    select * into v_previo from public.pagos where id = p_id;
    if found then
        if v_previo.registrado_por = auth.uid() and v_previo.temporada_id = p_temporada
            and v_previo.cuota_id = p_cuota and v_previo.de_id = p_usuario
            and v_previo.importe_centimos = v_importe and v_previo.metodo = p_metodo then
            return v_previo.estado;
        end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if exists (select 1 from public.pagos where cuota_id = p_cuota and de_id = p_usuario
        and estado in ('pendiente','confirmado')) then
        raise exception 'Esta cuota ya está pagada o pendiente de confirmar.';
    end if;
    if v_rol = 'propietario' then v_estado := 'confirmado'; end if;
    insert into public.pagos(id, temporada_id, de_id, cuota_id, importe_centimos, metodo, estado,
        registrado_por, resuelto_por, resuelto_el)
    values (p_id, p_temporada, p_usuario, p_cuota, v_importe, p_metodo, v_estado, auth.uid(),
        case when v_estado = 'confirmado' then auth.uid() end, case when v_estado = 'confirmado' then now() end);
    return v_estado;
end;
$$;

drop function public.iniciar_pago_tarjeta(uuid, uuid, uuid);
drop function privado.iniciar_pago_tarjeta(uuid, uuid, uuid);
create function privado.iniciar_pago_tarjeta(
    p_temporada uuid, p_id uuid, p_cuota uuid, p_importe_esperado bigint
) returns table (pago_id uuid, importe_centimos bigint, concepto text, sesion text)
language plpgsql security definer set search_path = '' as $$
declare
    v_importe bigint;
    v_concepto text;
    v_previo public.pagos;
begin
    perform privado.exigir_miembro(p_temporada);
    select c.importe_centimos, q.concepto into v_importe, v_concepto
    from public.cargos_cuota c join public.cuotas q on q.id = c.cuota_id
    where c.temporada_id = p_temporada and c.cuota_id = p_cuota and c.usuario_id = auth.uid();
    if not found then raise exception 'La cuota ya no existe.'; end if;
    if v_importe is distinct from p_importe_esperado then
        raise exception 'El importe de la cuota ha cambiado. Revisa el cobro antes de pagar.';
    end if;
    select * into v_previo from public.pagos where cuota_id = p_cuota and de_id = auth.uid()
        and estado in ('pendiente','confirmado');
    if found then
        if v_previo.estado = 'pendiente' and v_previo.metodo = 'tarjeta' then
            return query select v_previo.id, v_previo.importe_centimos, v_concepto, v_previo.stripe_sesion;
            return;
        end if;
        raise exception 'Esta cuota ya está pagada o pendiente de confirmar.';
    end if;
    insert into public.pagos(id, temporada_id, de_id, cuota_id, importe_centimos, metodo, estado, registrado_por)
    values (p_id, p_temporada, auth.uid(), p_cuota, v_importe, 'tarjeta', 'pendiente', auth.uid());
    return query select p_id, v_importe, v_concepto, null::text;
end;
$$;

create function public.pagar_cuota(
    p_temporada uuid, p_id uuid, p_cuota uuid, p_usuario uuid, p_metodo text, p_importe_esperado bigint
) returns text language sql security invoker set search_path = '' as $$
    select privado.pagar_cuota(p_temporada, p_id, p_cuota, p_usuario, p_metodo, p_importe_esperado)
$$;
create function public.iniciar_pago_tarjeta(p_temporada uuid, p_id uuid, p_cuota uuid, p_importe_esperado bigint)
returns table (pago_id uuid, importe_centimos bigint, concepto text, sesion text)
language sql security invoker set search_path = '' as $$
    select * from privado.iniciar_pago_tarjeta(p_temporada, p_id, p_cuota, p_importe_esperado)
$$;
revoke all on function public.pagar_cuota(uuid, uuid, uuid, uuid, text, bigint),
    privado.pagar_cuota(uuid, uuid, uuid, uuid, text, bigint),
    public.iniciar_pago_tarjeta(uuid, uuid, uuid, bigint), privado.iniciar_pago_tarjeta(uuid, uuid, uuid, bigint)
    from public, anon;
grant execute on function public.pagar_cuota(uuid, uuid, uuid, uuid, text, bigint),
    privado.pagar_cuota(uuid, uuid, uuid, uuid, text, bigint),
    public.iniciar_pago_tarjeta(uuid, uuid, uuid, bigint), privado.iniciar_pago_tarjeta(uuid, uuid, uuid, bigint)
    to authenticated;

-- Una reserva utiliza siempre los mismos parámetros de Checkout. Las reservas
-- anteriores sin sesión conocida pudieron crearla antes de guardar su ID:
-- hasta conciliarlas, solo un evento firmado puede resolver esos pagos.
create table privado.preparaciones_checkout (
    pago uuid primary key references public.pagos(id) on delete cascade,
    vuelta text,
    correo text,
    concepto text,
    expira_el timestamptz,
    check ((vuelta is null) = (expira_el is null) and (concepto is null) = (expira_el is null))
);
revoke all on privado.preparaciones_checkout from public, anon, authenticated;
insert into privado.preparaciones_checkout(pago)
select id from public.pagos where metodo = 'tarjeta' and estado = 'pendiente' and stripe_sesion is null;

create function privado.preparar_checkout(p_pago uuid, p_vuelta text, p_correo text)
returns table (vuelta text, correo text, expira_el timestamptz, concepto text)
language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
    v_datos privado.preparaciones_checkout;
begin
    select * into strict v_pago from public.pagos where id = p_pago and metodo = 'tarjeta' for update;
    if v_pago.estado <> 'pendiente' then raise exception 'Esta cuota ya no está pendiente.'; end if;
    select * into v_datos from privado.preparaciones_checkout where pago = p_pago;
    if not found then
        if v_pago.stripe_sesion is not null then raise exception 'Ya existe una sesión para esta cuota.'; end if;
        insert into privado.preparaciones_checkout(pago, vuelta, correo, expira_el, concepto)
        select p_pago, p_vuelta, p_correo, now() + interval '1 hour', q.concepto from public.cuotas q
        where q.id = v_pago.cuota_id returning * into strict v_datos;
    end if;
    if v_datos.expira_el is null then raise exception 'El pago anterior está pendiente de conciliación.'; end if;
    return query select v_datos.vuelta, v_datos.correo, v_datos.expira_el, v_datos.concepto;
end;
$$;

-- El bloqueo de temporada respeta el orden de pagar_cuota y editar_cargo.
-- El webhook también debe poder terminar un pago si se archivó la temporada.
create function privado.bloquear_temporada_de_pago(p_pago uuid) returns void
language sql set search_path = '' as $$
    select from public.temporadas t join public.pagos p on p.temporada_id = t.id
    where p.id = p_pago for update of t
$$;
revoke all on function privado.bloquear_temporada_de_pago(uuid) from public, anon, authenticated;

create or replace function privado.asociar_sesion_stripe(p_pago uuid, p_sesion text)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
begin
    perform privado.bloquear_temporada_de_pago(p_pago);
    select * into strict v_pago from public.pagos where id = p_pago and metodo = 'tarjeta' for update;
    if nullif(p_sesion, '') is null or v_pago.estado <> 'pendiente'
        or (v_pago.stripe_sesion is not null and v_pago.stripe_sesion <> p_sesion) then
        raise exception 'Esa sesión de tarjeta ya no está disponible.';
    end if;
    if v_pago.stripe_sesion is null then
        update public.pagos set stripe_sesion = p_sesion where id = p_pago;
    end if;
end;
$$;

create or replace function privado.confirmar_pago_tarjeta(p_pago uuid, p_sesion text, p_importe_centimos bigint)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
begin
    perform privado.bloquear_temporada_de_pago(p_pago);
    select * into strict v_pago from public.pagos where id = p_pago and metodo = 'tarjeta' for update;
    if nullif(p_sesion, '') is null or (v_pago.stripe_sesion is not null and v_pago.stripe_sesion <> p_sesion) then
        raise exception 'La sesión de Stripe no coincide con el pago.';
    end if;
    if v_pago.importe_centimos is distinct from p_importe_centimos then
        raise exception 'Stripe ha cobrado un importe distinto del pago.';
    end if;
    if v_pago.estado = 'confirmado' then return false; end if;
    if v_pago.estado <> 'pendiente' then raise exception 'Ese pago ya está cerrado.'; end if;
    if not exists (select 1 from public.cargos_cuota c where c.cuota_id = v_pago.cuota_id
        and c.usuario_id = v_pago.de_id and c.importe_centimos = p_importe_centimos) then
        raise exception 'El importe del cargo no coincide con el pago.';
    end if;
    update public.pagos set estado = 'confirmado', stripe_sesion = p_sesion,
        resuelto_por = null, resuelto_el = now() where id = p_pago;
    return true;
end;
$$;

drop function public.cancelar_pago_tarjeta(uuid);
drop function privado.cancelar_pago_tarjeta(uuid);
create function privado.cancelar_pago_tarjeta(p_pago uuid, p_sesion text)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
begin
    perform privado.bloquear_temporada_de_pago(p_pago);
    select * into strict v_pago from public.pagos where id = p_pago and metodo = 'tarjeta' for update;
    if nullif(p_sesion, '') is null or (v_pago.stripe_sesion is not null and v_pago.stripe_sesion <> p_sesion) then
        raise exception 'La sesión de Stripe no coincide con el pago.';
    end if;
    if v_pago.estado = 'pendiente' then
        update public.pagos set estado = 'cancelado', stripe_sesion = p_sesion,
            resuelto_el = now() where id = p_pago;
    end if;
end;
$$;

create function privado.descartar_checkout_no_creado(p_pago uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.bloquear_temporada_de_pago(p_pago);
    update public.pagos p set estado = 'cancelado', resuelto_el = now()
    where p.id = p_pago and p.metodo = 'tarjeta' and p.estado = 'pendiente' and p.stripe_sesion is null
        and exists (select 1 from privado.preparaciones_checkout c where c.pago = p.id and c.expira_el is not null);
end;
$$;

create function public.preparar_checkout(p_pago uuid, p_vuelta text, p_correo text)
returns table (vuelta text, correo text, expira_el timestamptz, concepto text)
language sql security invoker set search_path = '' as $$
    select * from privado.preparar_checkout(p_pago, p_vuelta, p_correo)
$$;
create function public.descartar_checkout_no_creado(p_pago uuid)
returns void language sql security invoker set search_path = '' as $$
    select privado.descartar_checkout_no_creado(p_pago)
$$;
create function public.cancelar_pago_tarjeta(p_pago uuid, p_sesion text)
returns void language sql security invoker set search_path = '' as $$
    select privado.cancelar_pago_tarjeta(p_pago, p_sesion)
$$;
revoke all on function privado.preparar_checkout(uuid, text, text), public.preparar_checkout(uuid, text, text),
    privado.descartar_checkout_no_creado(uuid), public.descartar_checkout_no_creado(uuid),
    privado.cancelar_pago_tarjeta(uuid, text), public.cancelar_pago_tarjeta(uuid, text)
    from public, anon, authenticated;
grant execute on function privado.preparar_checkout(uuid, text, text), public.preparar_checkout(uuid, text, text),
    privado.descartar_checkout_no_creado(uuid), public.descartar_checkout_no_creado(uuid),
    privado.cancelar_pago_tarjeta(uuid, text), public.cancelar_pago_tarjeta(uuid, text)
    to service_role;
