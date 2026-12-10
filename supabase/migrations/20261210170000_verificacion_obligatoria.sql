-- Escaneo de seguridad del 10/12: la verificación en dos pasos solo protegía
-- el panel del administrador. Con la contraseña robada (sesión aal1) se podía
-- usar el resto de la app como esa persona e incluso borrar su cuenta.
-- Ahora, si una cuenta tiene una app de verificación activada, la base de
-- datos rechaza toda petición hasta que se confirme el código (aal2):
--   * la API (REST y funciones) con un pre-request de PostgREST;
--   * lecturas y tiempo real con una política restrictiva en cada tabla;
--   * archivos con otra política restrictiva en storage.objects.
-- Las funciones del servidor lo comprueban aparte (quienLlama).
begin;

create function privado.falta_segundo_paso() returns boolean
language sql stable security definer set search_path = '' as $$
    select coalesce(auth.jwt()->>'aal', '') <> 'aal2'
       and exists (select 1 from auth.mfa_factors f
                   where f.user_id = auth.uid() and f.status = 'verified');
$$;

create function privado.antes_de_cada_peticion() returns void
language plpgsql stable security invoker set search_path = '' as $$
begin
    if privado.falta_segundo_paso() then
        raise exception 'Confirma tu identidad con el código de tu app de verificación.'
            using errcode = '42501';
    end if;
end;
$$;

revoke all on function privado.falta_segundo_paso(), privado.antes_de_cada_peticion()
    from public, anon, authenticated;
-- PostgREST llama al pre-request con el rol de cada petición, también anónima.
grant usage on schema privado to anon;
grant execute on function privado.falta_segundo_paso(), privado.antes_de_cada_peticion()
    to anon, authenticated, service_role;

alter role authenticator set pgrst.db_pre_request to 'privado.antes_de_cada_peticion';
notify pgrst, 'reload config';

do $$
declare t record;
begin
    for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'public' and c.relkind = 'r' loop
        execute format(
            'create policy segundo_paso on public.%I as restrictive for select to authenticated
             using (not (select privado.falta_segundo_paso()))', t.relname);
    end loop;
end $$;

create policy segundo_paso on storage.objects as restrictive for all to authenticated
    using (not (select privado.falta_segundo_paso()))
    with check (not (select privado.falta_segundo_paso()));

commit;
