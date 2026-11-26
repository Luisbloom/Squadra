-- La reserva caduca si termina el proceso antes de registrar el resultado.
alter table public.cargos_cuota
    add column reserva_aviso uuid,
    add column reservado_el timestamptz,
    add column primer_intento_aviso timestamptz;

create function privado.reservar_recordatorios()
returns table (cuota uuid, usuario uuid, reserva uuid, correo text, asunto text, texto text)
language sql security definer set search_path = '' as $$
    with pendientes as (
        select c.cuota_id, c.usuario_id, c.importe_centimos, q.concepto, q.fecha_limite, t.nombre_equipo
        from public.cargos_cuota c join public.cuotas q on q.id = c.cuota_id
        join public.temporadas t on t.id = c.temporada_id
        where t.archivada_el is null and q.fecha_limite < current_date and c.recordado_el is null
            and (c.reservado_el is null or c.reservado_el < now() - interval '10 minutes')
            and (c.primer_intento_aviso is null or c.primer_intento_aviso > now() - interval '23 hours')
            and not exists (select 1 from public.pagos p where p.cuota_id = c.cuota_id
                and p.de_id = c.usuario_id and p.estado in ('pendiente','confirmado'))
        order by q.fecha_limite, c.cuota_id, c.usuario_id
        limit 25 for update of c skip locked
    ), reservas as (
        update public.cargos_cuota c set reserva_aviso = gen_random_uuid(), reservado_el = now(),
            primer_intento_aviso = coalesce(c.primer_intento_aviso, now())
        from pendientes a where (c.cuota_id,c.usuario_id) = (a.cuota_id,a.usuario_id)
        returning c.cuota_id, c.usuario_id, c.reserva_aviso, a.importe_centimos, a.concepto, a.fecha_limite, a.nombre_equipo
    )
    select r.cuota_id, r.usuario_id, r.reserva_aviso, u.email::text,
        format('Cuota vencida: %s', r.concepto),
        format('La cuota «%s» de %s (%s) venció el %s y sigue pendiente. Puedes pagarla desde Tesorería, en Squadra.',
            r.concepto, r.nombre_equipo, privado.euros(r.importe_centimos), to_char(r.fecha_limite, 'DD/MM/YYYY'))
    from reservas r join auth.users u on u.id = r.usuario_id
$$;

create function public.finalizar_recordatorio(p_cuota uuid, p_usuario uuid, p_reserva uuid, p_estado text)
returns void language sql security invoker set search_path = '' as $$
    update public.cargos_cuota set recordado_el = case when p_estado = 'aceptado' then now() end,
        primer_intento_aviso = case when p_estado = 'rechazado' and primer_intento_aviso = reservado_el then null else primer_intento_aviso end,
        reserva_aviso = null, reservado_el = case when p_estado = 'incierto' then reservado_el end
    where cuota_id = p_cuota and usuario_id = p_usuario and reserva_aviso = p_reserva
        and p_estado in ('aceptado','rechazado','incierto')
$$;

revoke all on function privado.reservar_recordatorios(), public.finalizar_recordatorio(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function privado.reservar_recordatorios(), public.finalizar_recordatorio(uuid,uuid,uuid,text) to service_role;
create function public.reservar_recordatorios()
returns table (cuota uuid, usuario uuid, reserva uuid, correo text, asunto text, texto text)
language sql security invoker set search_path = '' as $$ select * from privado.reservar_recordatorios() $$;
revoke all on function public.reservar_recordatorios() from public,anon,authenticated;
grant execute on function public.reservar_recordatorios() to service_role;
