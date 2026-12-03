-- Huella de lo que cada usuario ve en cada tabla protegida (solo lectura).
-- Se ejecuta antes y después de cambiar políticas: la salida debe ser idéntica.
\set ON_ERROR_STOP on
create temp table t_usuarios as
    select id from auth.users where email not like '%@carga.squadra.test'
    union all (select id from auth.users where email like '%@carga.squadra.test' order by email limit 40);
grant select on t_usuarios to authenticated;
create temp table t_huella (usuario uuid, tabla text, filas bigint, huella text);
grant insert on t_huella to authenticated;
do $$
declare u uuid; t text; cols text;
begin
    for u in select id from t_usuarios loop
        reset role;
        perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated')::text, true);
        perform set_config('request.jwt.claim.sub', u::text, true);
        set local role authenticated;
        foreach t in array array['actas','actividades','asistencias','cargos_cuota','cuotas','estadisticas_partido',
            'fichas_documentos','gastos','invitaciones','miembros','pagos','rectificaciones_gasto','repartos',
            'salidas_caja','temporadas'] loop
            -- Solo las columnas que authenticated puede leer (algunas tablas tienen permisos por columna).
            select string_agg(quote_ident(column_name), ',' order by column_name) into cols
            from information_schema.column_privileges
            where table_schema = 'public' and table_name = t and grantee = 'authenticated' and privilege_type = 'SELECT';
            execute format('insert into t_huella select %L, %L, count(*), md5(coalesce(string_agg(x::text, %L order by x::text), %L)) from (select %s from public.%I) x', u, t, ',', '', cols, t);
        end loop;
        reset role;
    end loop;
end $$;
select tabla, sum(filas) as filas, md5(string_agg(usuario::text || huella, '' order by usuario)) from t_huella group by tabla order by tabla;
