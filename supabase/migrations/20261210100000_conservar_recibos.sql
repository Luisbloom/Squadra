-- Conservación de pagos y recibos (normativa española): los justificantes de
-- cobro se guardan 6 años (art. 30 del Código de Comercio; la Ley General
-- Tributaria, art. 66, pide 4). Un pago confirmado o anulado ya generó recibo:
-- no se puede borrar por ningún camino (función, cascada ni TRUNCATE) hasta
-- pasado ese plazo. Al eliminar la cuenta, sus temporadas en solitario con
-- recibos se archivan y se anonimizan en lugar de borrarse (art. 17.3.b RGPD).
begin;

create function privado.conservar_pagos() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    if tg_op = 'TRUNCATE' then
        raise exception 'Los pagos se conservan: no se pueden vaciar.' using errcode = '42501';
    end if;
    if old.estado in ('confirmado', 'anulado') and old.registrado_el > now() - interval '6 years' then
        raise exception 'Este pago tiene recibo y debe conservarse 6 años.' using errcode = '42501';
    end if;
    return old;
end;
$$;
revoke all on function privado.conservar_pagos() from public, anon, authenticated;
create trigger conservar_pagos before delete on public.pagos
    for each row execute function privado.conservar_pagos();
create trigger conservar_pagos_truncate before truncate on public.pagos
    for each statement execute function privado.conservar_pagos();

-- Igual que en 20261204120000_eliminar_cuenta.sql salvo v_solas, que excluye
-- (y archiva) las temporadas con recibos.
create or replace function privado.eliminar_cuenta(p_usuario uuid, p_comprobar boolean)
returns table (bucket text, ruta text)
language plpgsql security definer set search_path = '' as $$
declare
    v_correo text;
    v_solas uuid[];
    v_con_recibos uuid[];
begin
    select lower(email) into v_correo from auth.users where id = p_usuario;
    if not found then raise exception 'La cuenta no existe.' using errcode = '42501'; end if;
    perform pg_advisory_xact_lock(hashtextextended('eliminar_cuenta:' || p_usuario::text, 0));

    if exists (select 1 from public.miembros m where m.usuario_id = p_usuario and m.cargo = 'responsable'
               and exists (select 1 from public.miembros o
                           where o.temporada_id = m.temporada_id and o.usuario_id <> p_usuario)) then
        raise exception 'Pasa el cargo de responsable a otra persona antes de borrar tu cuenta.'
            using errcode = 'P0001';
    end if;

    select coalesce(array_agg(m.temporada_id) filter (where not r.hay), '{}'),
           coalesce(array_agg(m.temporada_id) filter (where r.hay), '{}')
    into v_solas, v_con_recibos
    from public.miembros m
    cross join lateral (select exists (select 1 from public.pagos p where p.temporada_id = m.temporada_id
                                       and p.estado in ('confirmado', 'anulado')) as hay) r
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

    delete from privado.dispositivos_push where usuario_id = p_usuario;
    delete from privado.avisos_enviados where usuario_id = p_usuario;
    delete from public.calendarios where usuario_id = p_usuario;
    if v_correo is not null then
        delete from public.invitaciones where correo = v_correo and usada_el is null;
    end if;
    delete from public.asistencias a
    using public.actividades act
    where a.usuario_id = p_usuario and act.temporada_id = a.temporada_id and act.id = a.actividad_id
      and act.fecha >= current_date
      and not exists (select 1 from public.actas x where x.actividad_id = act.id);

    delete from public.pagos where temporada_id = any (v_solas);
    delete from public.salidas_caja where temporada_id = any (v_solas);
    delete from public.cuotas where temporada_id = any (v_solas);
    delete from public.gastos where temporada_id = any (v_solas);
    delete from public.fichas_documentos where temporada_id = any (v_solas);
    delete from public.actividades where temporada_id = any (v_solas);
    delete from public.invitaciones where temporada_id = any (v_solas);
    delete from public.miembros where temporada_id = any (v_solas);
    delete from public.temporadas where id = any (v_solas);
    update public.temporadas set archivada_el = coalesce(archivada_el, now())
    where id = any (v_con_recibos);

    if not exists (select 1 from public.miembros where usuario_id = p_usuario) then
        delete from auth.users where id = p_usuario;
        return;
    end if;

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

commit;
