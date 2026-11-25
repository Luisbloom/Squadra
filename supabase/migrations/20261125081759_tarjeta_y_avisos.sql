-- Pago con tarjeta (Stripe, modo prueba) y avisos por correo (Resend).
-- Las Edge Functions llaman a estas funciones: las de Stripe y las de correo
-- solo con la clave de servicio, que nunca sale del servidor.

alter table public.pagos add column if not exists stripe_sesion text unique;
alter table public.cargos_cuota add column if not exists recordado_el timestamptz;

-- 1. El jugador pide pagar su cuota con tarjeta (la Edge Function lo llama con
-- su sesión). Se reserva un pago pendiente por el importe del cargo; si ya
-- hay uno con tarjeta reciente, se reutiliza; si caducó (la sesión de Stripe
-- dura 31 minutos), se cancela y se crea otro.
create or replace function privado.iniciar_pago_tarjeta(p_temporada uuid, p_id uuid, p_cuota uuid)
returns table (pago_id uuid, importe_centimos bigint, concepto text, sesion text)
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
    select * into v_previo from public.pagos
    where cuota_id = p_cuota and de_id = auth.uid() and estado = 'pendiente' and metodo = 'tarjeta';
    if found then
        if v_previo.registrado_el > now() - interval '35 minutes' then
            return query select v_previo.id, v_previo.importe_centimos, v_concepto, v_previo.stripe_sesion;
            return;
        end if;
        update public.pagos set estado = 'cancelado', resuelto_el = now() where id = v_previo.id;
    end if;
    if exists (select 1 from public.pagos where cuota_id = p_cuota and de_id = auth.uid()
        and estado in ('pendiente','confirmado')) then
        raise exception 'Esta cuota ya está pagada o pendiente de confirmar.';
    end if;
    insert into public.pagos(id, temporada_id, de_id, a_id, cuota_id, importe_centimos, metodo, estado, registrado_por)
    values (p_id, p_temporada, auth.uid(), null, p_cuota, v_importe, 'tarjeta', 'pendiente', auth.uid());
    return query select p_id, v_importe, v_concepto, null::text;
end;
$$;
revoke all on function privado.iniciar_pago_tarjeta(uuid, uuid, uuid) from public, anon, authenticated;

-- 2. Solo el servidor: guarda la sesión de Stripe creada para el pago.
create or replace function privado.asociar_sesion_stripe(p_pago uuid, p_sesion text)
returns void language sql security definer set search_path = '' as $$
    update public.pagos set stripe_sesion = p_sesion
    where id = p_pago and metodo = 'tarjeta' and estado = 'pendiente' and stripe_sesion is null
$$;
revoke all on function privado.asociar_sesion_stripe(uuid, text) from public, anon, authenticated;

-- 3. Solo el servidor, desde el webhook firmado: Stripe ha cobrado. Devuelve
-- true la primera vez y false si el aviso llega repetido. El importe cobrado
-- tiene que ser el del pago.
create or replace function privado.confirmar_pago_tarjeta(p_pago uuid, p_sesion text, p_importe_centimos bigint)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    v_pago public.pagos;
begin
    select * into v_pago from public.pagos where id = p_pago and metodo = 'tarjeta' for update;
    if not found then raise exception 'Pago con tarjeta desconocido.'; end if;
    if v_pago.estado = 'confirmado' then return false; end if;
    if v_pago.importe_centimos <> p_importe_centimos then
        raise exception 'Stripe ha cobrado un importe distinto del pago.';
    end if;
    -- Un aviso tardío de un pago que ya se dio por caducado también cuenta:
    -- el dinero se cobró.
    update public.pagos set estado = 'confirmado', stripe_sesion = coalesce(stripe_sesion, p_sesion),
        resuelto_por = null, resuelto_el = now()
    where id = p_pago;
    return true;
end;
$$;
revoke all on function privado.confirmar_pago_tarjeta(uuid, text, bigint) from public, anon, authenticated;

create or replace function privado.cancelar_pago_tarjeta(p_pago uuid)
returns void language sql security definer set search_path = '' as $$
    update public.pagos set estado = 'cancelado', resuelto_el = now()
    where id = p_pago and metodo = 'tarjeta' and estado = 'pendiente'
$$;
revoke all on function privado.cancelar_pago_tarjeta(uuid) from public, anon, authenticated;

create or replace function privado.euros(p_centimos bigint)
returns text language sql immutable set search_path = '' as $$
    select replace(to_char(p_centimos / 100.0, 'FM999999990.00'), '.', ',') || ' €'
$$;
revoke all on function privado.euros(bigint) from public, anon, authenticated;

-- Los correos de un aviso: a quién va y qué dice. Solo el servidor, y solo si
-- [p_actor] es quien de verdad hizo lo que se avisa (o null, el propio
-- servidor, para el recibo de Stripe). Nunca devuelve importes de otros.
create or replace function privado.correos_aviso(p_actor uuid, p_tipo text, p_id uuid, p_codigo text default null)
returns table (correo text, asunto text, texto text)
language plpgsql stable security definer set search_path = '' as $$
declare
    v_inv public.invitaciones;
    v_pago public.pagos;
    v_cuota public.cuotas;
    v_equipo text;
    v_nombre text;
    v_receptor uuid;
begin
    if p_tipo = 'invitacion' then
        select * into v_inv from public.invitaciones where id = p_id;
        if not found or v_inv.codigo_hash <> sha256(convert_to(coalesce(p_codigo, ''), 'UTF8'))
            or v_inv.usada_el is not null or v_inv.revocada_el is not null or v_inv.caduca_el <= now()
            or not exists (select 1 from public.miembros where temporada_id = v_inv.temporada_id
                and usuario_id = p_actor and rol = 'propietario') then
            return;
        end if;
        select t.nombre_equipo || ' · ' || t.nombre into v_equipo from public.temporadas t where t.id = v_inv.temporada_id;
        select nombre_visible into v_nombre from public.perfiles where id = p_actor;
        return query select v_inv.correo,
            format('%s te invita a %s', v_nombre, v_equipo),
            format(E'%s te ha invitado a %s como %s.\n\nAbre Squadra, entra (o crea tu cuenta) con este correo y escribe el código:\n\n%s\n\nCaduca el %s.',
                v_nombre, v_equipo, v_inv.cargo, p_codigo, to_char(v_inv.caduca_el at time zone 'Europe/Madrid', 'DD/MM/YYYY'));
    elsif p_tipo = 'cuota' then
        select * into v_cuota from public.cuotas where id = p_id;
        if not found or v_cuota.autor_id <> p_actor then return; end if;
        select t.nombre_equipo into v_equipo from public.temporadas t where t.id = v_cuota.temporada_id;
        return query select u.email::text,
            format('Nueva cuota en %s: %s', v_equipo, v_cuota.concepto),
            format(E'El responsable de %s te pide %s por «%s»%s.\n\nPuedes pagarla desde Tesorería, en Squadra.',
                v_equipo, privado.euros(c.importe_centimos), v_cuota.concepto,
                case when v_cuota.fecha_limite is null then ''
                     else ' antes del ' || to_char(v_cuota.fecha_limite, 'DD/MM/YYYY') end)
        from public.cargos_cuota c join auth.users u on u.id = c.usuario_id
        where c.cuota_id = p_id and c.usuario_id <> p_actor;
    elsif p_tipo in ('pago', 'recibo') then
        select * into v_pago from public.pagos where id = p_id;
        if not found then return; end if;
        select t.nombre_equipo into v_equipo from public.temporadas t where t.id = v_pago.temporada_id;
        if p_tipo = 'pago' then
            -- Quien declara un pago avisa a quien tiene que confirmarlo.
            if v_pago.estado <> 'pendiente' or v_pago.metodo = 'tarjeta' or v_pago.registrado_por <> p_actor then return; end if;
            v_receptor := coalesce(v_pago.a_id, (select usuario_id from public.miembros
                where temporada_id = v_pago.temporada_id and cargo = 'responsable'));
            select nombre_visible into v_nombre from public.perfiles where id = v_pago.de_id;
            return query select u.email::text,
                format('%s dice que te ha pagado %s', v_nombre, privado.euros(v_pago.importe_centimos)),
                format(E'%s dice que te ha pagado %s por %s en %s.\n\nCuando lo recibas, confírmalo en Tesorería. Hasta entonces no cuenta.',
                    v_nombre, privado.euros(v_pago.importe_centimos), lower(v_pago.metodo), v_equipo)
            from auth.users u where u.id = v_receptor;
        else
            -- El recibo lo pide quien confirmó el pago, o el servidor (Stripe).
            if v_pago.estado <> 'confirmado' or v_pago.resuelto_por is distinct from p_actor then return; end if;
            return query select u.email::text,
                format('Pago confirmado: %s', privado.euros(v_pago.importe_centimos)),
                format(E'Tu pago de %s %s en %s está confirmado (%s, %s).',
                    privado.euros(v_pago.importe_centimos),
                    case when v_pago.a_id is null then 'a la caja del equipo'
                         else 'a ' || (select nombre_visible from public.perfiles where id = v_pago.a_id) end,
                    v_equipo, initcap(v_pago.metodo), to_char(v_pago.resuelto_el at time zone 'Europe/Madrid', 'DD/MM/YYYY HH24:MI'))
            from auth.users u where u.id = v_pago.de_id;
        end if;
    end if;
end;
$$;
revoke all on function privado.correos_aviso(uuid, text, uuid, text) from public, anon, authenticated;

-- Recordatorio de cuotas vencidas sin pagar: una sola vez por cargo. Marca y
-- devuelve en la misma sentencia, así dos ejecuciones no avisan dos veces.
create or replace function privado.recordatorios_vencidos()
returns table (correo text, asunto text, texto text)
language sql security definer set search_path = '' as $$
    with marcados as (
        update public.cargos_cuota c set recordado_el = now()
        from public.cuotas q, public.temporadas t
        where q.id = c.cuota_id and t.id = c.temporada_id and t.archivada_el is null
            and q.fecha_limite < current_date and c.recordado_el is null
            and not exists (select 1 from public.pagos p where p.cuota_id = c.cuota_id
                and p.de_id = c.usuario_id and p.estado in ('pendiente','confirmado'))
        returning c.usuario_id, c.importe_centimos, q.concepto, q.fecha_limite, t.nombre_equipo
    )
    select u.email::text,
        format('Cuota vencida: %s', m.concepto),
        format(E'La cuota «%s» de %s (%s) venció el %s y sigue pendiente.\n\nPuedes pagarla desde Tesorería, en Squadra.',
            m.concepto, m.nombre_equipo, privado.euros(m.importe_centimos), to_char(m.fecha_limite, 'DD/MM/YYYY'))
    from marcados m join auth.users u on u.id = m.usuario_id
$$;
revoke all on function privado.recordatorios_vencidos() from public, anon, authenticated;

-- Envoltorios para la API. iniciar_pago_tarjeta lo usa la sesión del jugador;
-- el resto, solo la clave de servicio.
create or replace function public.iniciar_pago_tarjeta(p_temporada uuid, p_id uuid, p_cuota uuid)
returns table (pago_id uuid, importe_centimos bigint, concepto text, sesion text)
language sql security invoker set search_path = '' as $$
    select * from privado.iniciar_pago_tarjeta(p_temporada, p_id, p_cuota)
$$;
create or replace function public.asociar_sesion_stripe(p_pago uuid, p_sesion text)
returns void language sql security invoker set search_path = '' as $$
    select privado.asociar_sesion_stripe(p_pago, p_sesion)
$$;
create or replace function public.confirmar_pago_tarjeta(p_pago uuid, p_sesion text, p_importe_centimos bigint)
returns boolean language sql security invoker set search_path = '' as $$
    select privado.confirmar_pago_tarjeta(p_pago, p_sesion, p_importe_centimos)
$$;
create or replace function public.cancelar_pago_tarjeta(p_pago uuid)
returns void language sql security invoker set search_path = '' as $$
    select privado.cancelar_pago_tarjeta(p_pago)
$$;
create or replace function public.correos_aviso(p_actor uuid, p_tipo text, p_id uuid, p_codigo text default null)
returns table (correo text, asunto text, texto text)
language sql security invoker set search_path = '' as $$
    select * from privado.correos_aviso(p_actor, p_tipo, p_id, p_codigo)
$$;
create or replace function public.recordatorios_vencidos()
returns table (correo text, asunto text, texto text)
language sql security invoker set search_path = '' as $$
    select * from privado.recordatorios_vencidos()
$$;
revoke all on function public.iniciar_pago_tarjeta(uuid, uuid, uuid), public.asociar_sesion_stripe(uuid, text),
    public.confirmar_pago_tarjeta(uuid, text, bigint), public.cancelar_pago_tarjeta(uuid),
    public.correos_aviso(uuid, text, uuid, text), public.recordatorios_vencidos() from public, anon, authenticated;
grant execute on function privado.iniciar_pago_tarjeta(uuid, uuid, uuid), public.iniciar_pago_tarjeta(uuid, uuid, uuid)
    to authenticated;
grant usage on schema privado to service_role;
grant execute on function privado.asociar_sesion_stripe(uuid, text), public.asociar_sesion_stripe(uuid, text),
    privado.confirmar_pago_tarjeta(uuid, text, bigint), public.confirmar_pago_tarjeta(uuid, text, bigint),
    privado.cancelar_pago_tarjeta(uuid), public.cancelar_pago_tarjeta(uuid),
    privado.correos_aviso(uuid, text, uuid, text), public.correos_aviso(uuid, text, uuid, text),
    privado.recordatorios_vencidos(), public.recordatorios_vencidos(), privado.euros(bigint) to service_role;
