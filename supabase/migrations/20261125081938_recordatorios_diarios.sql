-- Cada día a las 8:00 (UTC) la base de datos llama a la Edge Function
-- «recordatorios» con un secreto propio guardado en Vault. La función lo
-- compara con el de aquí, así nadie más puede lanzar los correos.
create extension if not exists pg_net;
create extension if not exists pg_cron;

select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'squadra_recordatorios')
where not exists (select 1 from vault.secrets where name = 'squadra_recordatorios');

create or replace function privado.secreto_recordatorios()
returns text language sql stable security definer set search_path = '' as $$
    select decrypted_secret from vault.decrypted_secrets where name = 'squadra_recordatorios'
$$;
revoke all on function privado.secreto_recordatorios() from public, anon, authenticated;
create or replace function public.secreto_recordatorios()
returns text language sql stable security invoker set search_path = '' as $$
    select privado.secreto_recordatorios()
$$;
revoke all on function public.secreto_recordatorios() from public, anon, authenticated;
grant execute on function privado.secreto_recordatorios(), public.secreto_recordatorios() to service_role;

select cron.schedule('squadra-recordatorios', '0 8 * * *', $$
    select net.http_post(
        url := 'https://yjajovrwnpobcwxffhsz.supabase.co/functions/v1/recordatorios',
        headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'x-squadra-cron', (select decrypted_secret from vault.decrypted_secrets where name = 'squadra_recordatorios')
        ),
        body := '{}'::jsonb
    )
$$);
