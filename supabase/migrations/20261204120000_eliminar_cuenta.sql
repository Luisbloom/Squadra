-- Parte legal: ceder el cargo de responsable y eliminar la cuenta (derecho de
-- supresión del RGPD y requisito de Google Play).
begin;

-- Ceder el cargo de responsable ----------------------------------------------
-- El responsable y el elegido se intercambian el cargo. También en temporadas
-- archivadas: si no, su responsable nunca podría borrar su cuenta.
create function privado.ceder_responsable(p_temporada uuid, p_usuario uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_cargo text;
begin
    perform privado.exigir_escritura(p_temporada, true, null, true);
    select cargo into v_cargo from public.miembros
    where temporada_id = p_temporada and usuario_id = p_usuario and cargo <> 'responsable';
    if v_cargo is null then raise exception 'Selecciona otro miembro de la temporada.'; end if;
    -- Primero se baja el actual: solo puede haber un responsable.
    update public.miembros set cargo = v_cargo
    where temporada_id = p_temporada and usuario_id = auth.uid();
    update public.miembros set cargo = 'responsable'
    where temporada_id = p_temporada and usuario_id = p_usuario;
end;
$$;
create function public.ceder_responsable(p_temporada uuid, p_usuario uuid)
returns void language sql security invoker set search_path = ''
as $$ select privado.ceder_responsable(p_temporada, p_usuario) $$;
revoke all on function privado.ceder_responsable(uuid, uuid), public.ceder_responsable(uuid, uuid)
    from public, anon, authenticated;
grant execute on function privado.ceder_responsable(uuid, uuid), public.ceder_responsable(uuid, uuid)
    to authenticated;

-- Cuentas eliminadas que siguen en la plantilla ----------------------------------
-- Siguen en sus equipos por la tesorería, pero ya no se las convoca ni se les
-- piden cuotas nuevas. La app las filtra; esto es la red por si no lo hace.
alter table public.perfiles add column eliminado_el timestamptz;

create function privado.rechazar_convocar_eliminado()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    if new.convocado and exists (select 1 from public.perfiles
                                 where id = new.usuario_id and eliminado_el is not null) then
        raise exception 'Esa persona ha eliminado su cuenta.';
    end if;
    return new;
end;
$$;
revoke all on function privado.rechazar_convocar_eliminado() from public, anon, authenticated;
create trigger sin_convocar_eliminados before insert or update of convocado on public.asistencias
    for each row execute function privado.rechazar_convocar_eliminado();

-- Sin error: «cobrar saldos» incluye a todos los deudores y no debe fallar.
create function privado.omitir_cargo_eliminado()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    if exists (select 1 from public.perfiles where id = new.usuario_id and eliminado_el is not null) then
        return null;
    end if;
    return new;
end;
$$;
revoke all on function privado.omitir_cargo_eliminado() from public, anon, authenticated;
create trigger sin_cargos_a_eliminados before insert on public.cargos_cuota
    for each row execute function privado.omitir_cargo_eliminado();

-- Eliminar la cuenta -----------------------------------------------------------
-- Solo la llama la Edge Function «eliminar-cuenta» (clave de servicio), que
-- antes comprueba la sesión. Va en dos pasos porque los archivos se borran con
-- la API de Storage (por SQL quedarían los bytes):
--   1. p_comprobar = true: rechaza si hay que ceder el cargo y devuelve los
--      archivos que borrar (la foto y los documentos de sus temporadas en
--      solitario). No cambia nada.
--   2. p_comprobar = false: borra lo personal y anonimiza lo que es de todos.
-- Los movimientos de tesorería se conservan: los saldos del equipo dependen de
-- ellos y los recibos de pago deben guardarse.
create function privado.eliminar_cuenta(p_usuario uuid, p_comprobar boolean)
returns table (bucket text, ruta text)
language plpgsql security definer set search_path = '' as $$
declare
    v_correo text;
    v_solas uuid[];
begin
    select lower(email) into v_correo from auth.users where id = p_usuario;
    if not found then raise exception 'La cuenta no existe.' using errcode = '42501'; end if;
    -- Serializa dos peticiones de borrado de la misma cuenta.
    perform pg_advisory_xact_lock(hashtextextended('eliminar_cuenta:' || p_usuario::text, 0));

    if exists (select 1 from public.miembros m where m.usuario_id = p_usuario and m.cargo = 'responsable'
               and exists (select 1 from public.miembros o
                           where o.temporada_id = m.temporada_id and o.usuario_id <> p_usuario)) then
        raise exception 'Pasa el cargo de responsable a otra persona antes de borrar tu cuenta.'
            using errcode = 'P0001';
    end if;

    -- Temporadas en las que es el único miembro: se borran enteras.
    select coalesce(array_agg(m.temporada_id), '{}') into v_solas
    from public.miembros m
    where m.usuario_id = p_usuario
      and not exists (select 1 from public.miembros o
                      where o.temporada_id = m.temporada_id and o.usuario_id <> p_usuario);

    if p_comprobar then
        return query
            select o.bucket_id::text, o.name::text from storage.objects o
            where (o.bucket_id = 'fotos-perfil' and o.name = p_usuario::text || '.jpg')
               or (o.bucket_id = 'documentos-temporada'
                   and split_part(o.name, '/', 1) = any (select unnest(v_solas)::text));
        return;
    end if;

    -- Lo que no afecta a nadie más.
    delete from privado.dispositivos_push where usuario_id = p_usuario;
    delete from privado.avisos_enviados where usuario_id = p_usuario;
    delete from public.calendarios where usuario_id = p_usuario;
    if v_correo is not null then
        delete from public.invitaciones where correo = v_correo and usada_el is null;
    end if;
    -- Respuestas a actividades que aún no tienen acta (las jugadas no cambian).
    delete from public.asistencias a
    using public.actividades act
    where a.usuario_id = p_usuario and act.temporada_id = a.temporada_id and act.id = a.actividad_id
      and act.fecha >= current_date
      and not exists (select 1 from public.actas x where x.actividad_id = act.id);

    -- Temporadas en solitario, con todo su contenido.
    delete from public.pagos where temporada_id = any (v_solas);
    delete from public.salidas_caja where temporada_id = any (v_solas);
    delete from public.cuotas where temporada_id = any (v_solas);
    delete from public.gastos where temporada_id = any (v_solas);
    delete from public.fichas_documentos where temporada_id = any (v_solas);
    delete from public.actividades where temporada_id = any (v_solas);
    delete from public.invitaciones where temporada_id = any (v_solas);
    delete from public.miembros where temporada_id = any (v_solas);
    delete from public.temporadas where id = any (v_solas);

    if not exists (select 1 from public.miembros where usuario_id = p_usuario) then
        -- Sin equipos, nada apunta ya a la cuenta: se borra entera (el perfil,
        -- las identidades y las sesiones caen en cascada).
        delete from auth.users where id = p_usuario;
        return;
    end if;

    -- Lo que es de todos se conserva, sin datos que la identifiquen.
    update public.perfiles set nombre_visible = 'Usuario eliminado', foto_revision = null,
        eliminado_el = now()
    where id = p_usuario;
    update public.invitaciones set correo = p_usuario::text || '@eliminado.invalid'
    where usada_por = p_usuario;
    delete from auth.identities where user_id = p_usuario;
    delete from auth.sessions where user_id = p_usuario;
    delete from auth.refresh_tokens where user_id = p_usuario::text;
    delete from auth.mfa_factors where user_id = p_usuario;
    delete from auth.one_time_tokens where user_id = p_usuario;
    update auth.users set email = null, phone = null, encrypted_password = '',
        raw_user_meta_data = '{}', raw_app_meta_data = '{}',
        email_confirmed_at = null, phone_confirmed_at = null, last_sign_in_at = null,
        banned_until = now() + interval '100 years', deleted_at = now()
    where id = p_usuario;
end;
$$;
create function public.eliminar_cuenta(p_usuario uuid, p_comprobar boolean)
returns table (bucket text, ruta text)
language sql security invoker set search_path = ''
as $$ select * from privado.eliminar_cuenta(p_usuario, p_comprobar) $$;
revoke all on function privado.eliminar_cuenta(uuid, boolean), public.eliminar_cuenta(uuid, boolean)
    from public, anon, authenticated;
grant execute on function privado.eliminar_cuenta(uuid, boolean), public.eliminar_cuenta(uuid, boolean)
    to service_role;

commit;
