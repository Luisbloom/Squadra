-- Códigos de invitación cortos (8 caracteres, p. ej. K7QM-2XPA) y enlace con QR.
-- El código se normaliza en el servidor: da igual mayúsculas, guiones o
-- espacios. Las invitaciones antiguas (UUID) siguen valiendo. La invitación
-- sigue atada al correo invitado: el código solo no basta para entrar.
begin;

create function privado.hash_codigo_invitacion(p_codigo text) returns bytea
language sql immutable set search_path = '' as $$
    select sha256(convert_to(
        case when btrim(p_codigo) ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
             then lower(btrim(p_codigo))
             else upper(regexp_replace(p_codigo, '[^A-Za-z0-9]', '', 'g'))
        end, 'UTF8'))
$$;
revoke all on function privado.hash_codigo_invitacion(text) from public, anon, authenticated;

-- El código pasa de uuid a texto: se recrean las funciones.
drop function public.crear_invitacion(uuid, text, text, uuid);
drop function privado.crear_invitacion(uuid, text, text, uuid);
drop function public.aceptar_invitacion(uuid);
drop function privado.aceptar_invitacion(uuid);

create function privado.crear_invitacion(p_temporada uuid, p_correo text, p_cargo text, p_codigo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_correo text := lower(btrim(p_correo));
    v_hash bytea := privado.hash_codigo_invitacion(p_codigo);
    v_id uuid;
begin
    perform privado.exigir_escritura(p_temporada, true);
    if char_length(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g')) not between 8 and 32 then
        raise exception 'Código de invitación no válido.';
    end if;
    select id into v_id from public.invitaciones where temporada_id = p_temporada
        and codigo_hash = v_hash and correo = v_correo and cargo = p_cargo;
    if found then return v_id; end if;
    perform pg_advisory_xact_lock(hashtextextended('crear_invitacion:' || p_temporada::text, 0));
    if (select count(*) from public.invitaciones where temporada_id = p_temporada
        and creada_el > now() - interval '1 day') >= 40 then
        raise exception 'Has enviado demasiadas invitaciones hoy. Inténtalo mañana.' using errcode = '54000';
    end if;
    if exists (select 1 from public.miembros m join auth.users u on u.id = m.usuario_id
        where m.temporada_id = p_temporada and lower(u.email) = v_correo) then
        raise exception 'Esta cuenta ya pertenece al equipo.';
    end if;
    if exists (select 1 from public.invitaciones where temporada_id = p_temporada and correo = v_correo
        and usada_el is null and revocada_el is null and caduca_el > clock_timestamp()) then
        raise exception 'Ya existe una invitación pendiente para ese correo.';
    end if;
    insert into public.invitaciones(temporada_id, correo, cargo, codigo_hash)
    values (p_temporada, v_correo, p_cargo, v_hash) returning id into v_id;
    return v_id;
end;
$$;

create function privado.aceptar_invitacion(p_codigo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_inv public.invitaciones%rowtype;
    v_archivada timestamptz;
    v_correo text;
begin
    select lower(email) into v_correo from auth.users where id = auth.uid() and email_confirmed_at is not null;
    if v_correo is null then raise exception 'Inicia sesión con un correo confirmado.' using errcode = '42501'; end if;
    select * into v_inv from public.invitaciones where codigo_hash = privado.hash_codigo_invitacion(p_codigo);
    if not found then raise exception 'Código de invitación desconocido.'; end if;
    select archivada_el into v_archivada from public.temporadas where id = v_inv.temporada_id for update;
    select * into strict v_inv from public.invitaciones where id = v_inv.id for update;
    if v_inv.usada_por = auth.uid() then return v_inv.temporada_id; end if;
    if v_inv.correo <> v_correo then raise exception 'La invitación pertenece a otra cuenta.' using errcode = '42501'; end if;
    if v_inv.revocada_el is not null then raise exception 'La invitación está revocada.'; end if;
    if v_inv.usada_el is not null then raise exception 'La invitación ya está usada.'; end if;
    if v_inv.caduca_el <= clock_timestamp() then raise exception 'La invitación ha caducado.'; end if;
    if v_archivada is not null then raise exception 'La temporada está archivada.'; end if;
    insert into public.miembros(temporada_id, usuario_id, cargo) values (v_inv.temporada_id, auth.uid(), v_inv.cargo)
    on conflict (temporada_id, usuario_id) do nothing;
    update public.invitaciones set usada_el = clock_timestamp(), usada_por = auth.uid() where id = v_inv.id;
    return v_inv.temporada_id;
end;
$$;

create function public.crear_invitacion(p_temporada uuid, p_correo text, p_cargo text, p_codigo text)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.crear_invitacion(p_temporada, p_correo, p_cargo, p_codigo) $$;
create function public.aceptar_invitacion(p_codigo text)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.aceptar_invitacion(p_codigo) $$;
revoke all on function privado.crear_invitacion(uuid, text, text, text), public.crear_invitacion(uuid, text, text, text),
    privado.aceptar_invitacion(text), public.aceptar_invitacion(text) from public, anon, authenticated;
grant execute on function privado.crear_invitacion(uuid, text, text, text), public.crear_invitacion(uuid, text, text, text),
    privado.aceptar_invitacion(text), public.aceptar_invitacion(text) to authenticated;

-- El correo de invitación enseña el código con guion (K7QM-2XPA).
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
            format(E'%s te ha invitado a %s como %s.\n\nPulsa «Unirme al equipo» o abre Squadra, entra (o crea tu cuenta) con este correo y escribe el código:\n\n%s\n\nCaduca el %s.',
                v_nombre, v_equipo, v_inv.cargo,
                case when p_codigo ~ '^[A-Z0-9]{8}$' then left(p_codigo, 4) || '-' || right(p_codigo, 4) else p_codigo end,
                to_char(v_inv.caduca_el at time zone 'Europe/Madrid', 'DD/MM/YYYY'));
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

commit;
