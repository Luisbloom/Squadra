-- Borra SOLO los datos de carga (@carga.squadra.test y temporadas «Carga »).
-- SOLO en el Supabase local: desactiva triggers durante la transacción.
\set ON_ERROR_STOP on
-- Solo en la pila local: hay que pedirlo expresamente con -v local=1.
\if :{?local}
\else
\echo 'Rechazado: estos datos son solo para el Supabase local. Añade -v local=1.'
\quit
\endif
begin;
set local session_replication_role = replica;
create temp table t_carga on commit drop as
    select id from public.temporadas where nombre like 'Carga %'
    and id in (select temporada_id from public.miembros m join auth.users u on u.id = m.usuario_id
               where u.email like '%@carga.squadra.test');
do $$
declare t text;
begin
    for t in select c.table_schema || '.' || c.table_name from information_schema.columns c
             join information_schema.tables x using (table_schema, table_name)
             where c.column_name = 'temporada_id' and x.table_type = 'BASE TABLE'
             and c.table_schema in ('public', 'privado') loop
        execute format('delete from %s where temporada_id in (select id from t_carga)', t);
    end loop;
end $$;
delete from public.temporadas where id in (select id from t_carga);
-- Con los triggers desactivados no hay cascadas: se borra a mano todo lo que
-- cuelga de los usuarios sintéticos (avisos, dispositivos y su cola).
delete from privado.cola_push where dispositivo_id in (select d.id from privado.dispositivos_push d
    join auth.users u on u.id = d.usuario_id where u.email like '%@carga.squadra.test');
do $$
declare t text;
begin
    for t in select c.table_schema || '.' || c.table_name from information_schema.columns c
             join information_schema.tables x using (table_schema, table_name)
             where c.column_name = 'usuario_id' and x.table_type = 'BASE TABLE'
             and c.table_schema in ('public', 'privado') loop
        execute format('delete from %s where usuario_id in (select id from auth.users where email like %L)', t, '%@carga.squadra.test');
    end loop;
end $$;
delete from public.perfiles where id in (select id from auth.users where email like '%@carga.squadra.test');
delete from auth.users where email like '%@carga.squadra.test';
commit;
