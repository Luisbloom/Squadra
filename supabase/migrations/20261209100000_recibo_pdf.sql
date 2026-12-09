-- Datos del recibo en PDF de un pago confirmado a la caja. Solo los ve quien
-- pagó (para descargarlo) y el servidor (para adjuntarlo al correo).
create function public.datos_recibo(p_pago uuid)
returns table (
    numero text,
    fecha timestamptz,
    importe_centimos bigint,
    concepto text,
    equipo text,
    temporada text,
    pagador text,
    metodo text
)
language sql stable security definer set search_path = '' as $$
    select 'R-' || to_char(p.resuelto_el at time zone 'Europe/Madrid', 'YYYYMMDD')
            || '-' || upper(left(replace(p.id::text, '-', ''), 8)),
        p.resuelto_el, p.importe_centimos,
        coalesce(c.concepto, 'Pago a la caja del equipo'),
        t.nombre_equipo, t.nombre, pf.nombre_visible, p.metodo
    from public.pagos p
    join public.temporadas t on t.id = p.temporada_id
    join public.perfiles pf on pf.id = p.de_id
    left join public.cuotas c on c.id = p.cuota_id
    where p.id = p_pago and p.estado = 'confirmado' and p.a_id is null
        and (p.de_id = (select auth.uid()) or (select auth.role()) = 'service_role')
$$;
revoke all on function public.datos_recibo(uuid) from public, anon;
grant execute on function public.datos_recibo(uuid) to authenticated, service_role;
