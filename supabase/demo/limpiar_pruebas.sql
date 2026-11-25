-- Borra las temporadas que crean las pruebas contra Supabase real
-- (test/supabase), con todo lo que cuelga de ellas. Solo las de la cuenta
-- prueba.responsable@squadra.test; la demo (ids d0000000-…) no se toca.
-- Los archivos que subieron las pruebas a Storage quedan huérfanos: Supabase
-- no deja borrarlos desde SQL (se quitan desde el panel de Storage).
begin;

create temporary table pruebas on commit drop as
select t.id from public.temporadas t
join public.miembros m on m.temporada_id = t.id and m.cargo = 'responsable'
join auth.users u on u.id = m.usuario_id
where u.email = 'prueba.responsable@squadra.test' and t.id::text not like 'd0000000%';

delete from public.pagos where temporada_id in (select id from pruebas);
delete from public.cuotas where temporada_id in (select id from pruebas);
delete from public.gastos where temporada_id in (select id from pruebas);
delete from public.salidas_caja where temporada_id in (select id from pruebas);
delete from public.actividades where temporada_id in (select id from pruebas);
delete from public.fichas_documentos where temporada_id in (select id from pruebas);
delete from public.invitaciones where temporada_id in (select id from pruebas);
delete from public.miembros where temporada_id in (select id from pruebas);
delete from public.temporadas where id in (select id from pruebas);

commit;
