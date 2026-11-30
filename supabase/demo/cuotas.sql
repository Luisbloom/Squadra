-- Ejecutar después de relleno.sql. Cada cifra corresponde a un cargo completo.
begin;

create temporary table cuotas_demo (id uuid primary key, concepto text, limite date, creada date) on commit drop;
insert into cuotas_demo values
 ('c0000000-0000-4000-8000-000000000001','Cuota de diciembre',current_date+7,current_date-5),
 ('c0000000-0000-4000-8000-000000000002','Equipación de invierno',null,current_date-3),
 ('c0000000-0000-4000-8000-000000000003','Inscripción al torneo municipal',current_date-2,current_date-12);

insert into public.cuotas (id, temporada_id, autor_id, concepto, creada_el, fecha_limite)
select c.id, m.temporada_id, m.usuario_id, c.concepto, c.creada, c.limite
from cuotas_demo c cross join public.miembros m
where m.temporada_id='d0000000-0000-4000-8000-000000000001' and m.cargo='responsable'
on conflict (id) do nothing;

-- Doce deportistas, dos tallas de equipación con distinto precio y una inscripción individual.
insert into public.cargos_cuota (temporada_id, cuota_id, usuario_id, importe_centimos)
select m.temporada_id, c.id, m.usuario_id,
       case when c.concepto='Cuota de diciembre' then 1500
            when c.concepto='Inscripción al torneo municipal' then 2000
            when u.email='ana@squadra.test' then 1750 else 2200 end
from cuotas_demo c cross join public.miembros m join auth.users u on u.id=m.usuario_id
where m.temporada_id='d0000000-0000-4000-8000-000000000001'
  and ((c.concepto='Cuota de diciembre' and u.email in (
      'ana@squadra.test','marcos@squadra.test','dani@squadra.test','sergio@squadra.test',
      'pablo@squadra.test','ivan@squadra.test','ruben@squadra.test','alex@squadra.test',
      'hugo@squadra.test','mario@squadra.test','leo@squadra.test','nico@squadra.test'))
    or (c.concepto='Equipación de invierno' and u.email in ('ana@squadra.test','marcos@squadra.test'))
    or (c.concepto='Inscripción al torneo municipal' and u.email='marcos@squadra.test'))
on conflict (cuota_id,usuario_id) do nothing;

commit;
