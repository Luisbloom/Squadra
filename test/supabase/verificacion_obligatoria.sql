-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Con una app de verificación activada, la sesión con solo la contraseña (aal1)
-- no puede usar la API; sin app, o con el código (aal2), todo sigue igual.
begin;
do $$
declare yo uuid := gen_random_uuid(); sin_politica text;
begin
    insert into auth.users(id, email, email_confirmed_at) values (yo, 'mfa@example.test', now());

    perform set_config('request.jwt.claims', json_build_object('sub', yo, 'aal', 'aal1')::text, true);
    if privado.falta_segundo_paso() then raise exception 'Pidió el código a una cuenta sin app'; end if;

    insert into auth.mfa_factors(id, user_id, friendly_name, factor_type, status, created_at, updated_at)
    values (gen_random_uuid(), yo, 'app', 'totp', 'verified', now(), now());
    if not privado.falta_segundo_paso() then raise exception 'Aceptó la contraseña sola con app activada'; end if;
    begin
        perform privado.antes_de_cada_peticion();
        raise exception 'El pre-request dejó pasar una sesión aal1';
    exception when insufficient_privilege then null;
    end;

    perform set_config('request.jwt.claims', json_build_object('sub', yo, 'aal', 'aal2')::text, true);
    if privado.falta_segundo_paso() then raise exception 'Rechazó una sesión con el código'; end if;

    select string_agg(c.relname, ', ') into sin_politica
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'r'
      and not exists (select 1 from pg_policies p where p.schemaname = 'public'
                      and p.tablename = c.relname and p.policyname = 'segundo_paso'
                      and p.permissive = 'RESTRICTIVE');
    if sin_politica is not null then
        raise exception 'Tablas sin la política segundo_paso: %', sin_politica;
    end if;
    if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
                   and policyname = 'segundo_paso') then
        raise exception 'Storage sin la política segundo_paso';
    end if;
end $$;
rollback;
