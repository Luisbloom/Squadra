-- El mismo pago confirmado crea un solo recibo. Conservar el mensaje inicial
-- permite reintentar con idéntica clave y contenido aunque cambie el perfil.
create table privado.recibos_tarjeta (
    pago uuid primary key references public.pagos(id) on delete cascade,
    correo text not null,
    asunto text not null,
    texto text not null,
    reserva uuid,
    reservado_el timestamptz,
    primer_intento timestamptz,
    aceptado_el timestamptz
);
revoke all on privado.recibos_tarjeta from public, anon, authenticated;
grant select, update on privado.recibos_tarjeta to service_role;

create function privado.encolar_recibo_tarjeta() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    insert into privado.recibos_tarjeta (pago, correo, asunto, texto)
    select new.id, c.correo, c.asunto, c.texto
    from privado.correos_aviso(null, 'recibo', new.id) c
    on conflict (pago) do nothing;
    return null;
end;
$$;
revoke all on function privado.encolar_recibo_tarjeta() from public, anon, authenticated;
create trigger encolar_recibo_tarjeta after update of estado on public.pagos
    for each row when (new.metodo = 'tarjeta' and new.estado = 'confirmado'
        and old.estado is distinct from new.estado)
    execute function privado.encolar_recibo_tarjeta();

create function public.reservar_recibos_tarjeta(p_pago uuid default null)
returns table (pago uuid, reserva uuid, correo text, asunto text, texto text)
language sql security invoker set search_path = '' as $$
    with pendientes as (
        select r.pago from privado.recibos_tarjeta r
        where (p_pago is null or r.pago = p_pago) and r.aceptado_el is null
            and (r.reservado_el is null or r.reservado_el < now() - interval '10 minutes')
            and (r.primer_intento is null or r.primer_intento > now() - interval '23 hours')
        order by r.reservado_el nulls first, r.pago
        limit 25 for update skip locked
    )
    update privado.recibos_tarjeta r set reserva = gen_random_uuid(), reservado_el = now(),
        primer_intento = coalesce(r.primer_intento, now())
    from pendientes p where r.pago = p.pago
    returning r.pago, r.reserva, r.correo, r.asunto, r.texto
$$;

create function public.finalizar_recibo_tarjeta(p_pago uuid, p_reserva uuid, p_estado text)
returns void language sql security invoker set search_path = '' as $$
    update privado.recibos_tarjeta set
        aceptado_el = case when p_estado = 'aceptado' then now() end,
        primer_intento = case when p_estado = 'rechazado' and primer_intento = reservado_el
            then null else primer_intento end,
        reserva = null
    where pago = p_pago and reserva = p_reserva
        and p_estado in ('aceptado','rechazado','incierto')
$$;
revoke all on function public.reservar_recibos_tarjeta(uuid),
    public.finalizar_recibo_tarjeta(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.reservar_recibos_tarjeta(uuid),
    public.finalizar_recibo_tarjeta(uuid,uuid,text) to service_role;
