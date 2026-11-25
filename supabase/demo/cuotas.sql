-- Cuota de ejemplo en la Liga de invierno: Lucía (responsable) pide 15 € a
-- todos los demás, con fecha límite dentro de una semana. Ana, Javi, Dani y
-- Hugo ya la han pagado (confirmado por Lucía); Marcos no.
-- Se puede volver a lanzar: no duplica nada.
with temporada as (select 'd0000000-0000-4000-8000-000000000001'::uuid as id),
cuota as (
    insert into public.cuotas (id, temporada_id, autor_id, concepto, creada_el, fecha_limite)
    select 'c0000000-0000-4000-8000-000000000001', t.id, m.usuario_id, 'Cuota de diciembre',
        now() - interval '5 days', current_date + 7
    from temporada t join public.miembros m on m.temporada_id = t.id and m.cargo = 'responsable'
    on conflict (id) do nothing
    returning id, temporada_id
)
insert into public.cargos_cuota (temporada_id, cuota_id, usuario_id, importe_centimos)
select c.temporada_id, c.id, m.usuario_id, 1500
from cuota c
join public.miembros m on m.temporada_id = c.temporada_id and m.cargo <> 'responsable';

insert into public.pagos (id, temporada_id, de_id, a_id, cuota_id, importe_centimos, metodo, estado,
    registrado_por, registrado_el, resuelto_por, resuelto_el)
select gen_random_uuid(), c.temporada_id, c.usuario_id, null, c.cuota_id, c.importe_centimos, 'bizum', 'confirmado',
    q.autor_id, now() - interval '2 days', q.autor_id, now() - interval '2 days'
from public.cargos_cuota c
join public.cuotas q on q.id = c.cuota_id
join public.perfiles p on p.id = c.usuario_id
where c.cuota_id = 'c0000000-0000-4000-8000-000000000001'
    and p.nombre_visible in ('Ana', 'Javi', 'Dani', 'Hugo')
    and not exists (select 1 from public.pagos x where x.cuota_id = c.cuota_id and x.de_id = c.usuario_id);
