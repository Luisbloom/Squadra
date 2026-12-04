-- Avisos push en la APK (Firebase Cloud Messaging). El dispositivo Android se
-- guarda como «fcm:<token>» en la misma tabla y recibe la misma cola de avisos;
-- la Edge Function «push» elige cómo entregar según el prefijo.
begin;

alter table privado.dispositivos_push
    alter column p256dh drop not null,
    alter column auth drop not null,
    add constraint claves_segun_tipo check (
        (endpoint like 'fcm:%' and p256dh is null and auth is null)
        or (endpoint like 'https://%' and p256dh is not null and auth is not null)
    );

create function public.activar_push_android(p_token text) returns void
language plpgsql security definer set search_path = '' as $$
declare
    yo uuid := auth.uid();
    destino text := 'fcm:' || p_token;
begin
    if yo is null then raise exception 'Inicia sesión.' using errcode = '42501'; end if;
    if p_token is null or length(p_token) not between 20 and 4096 or p_token !~ '^[A-Za-z0-9_:-]+$' then
        raise exception 'Suscripción de avisos no válida.';
    end if;
    perform pg_advisory_xact_lock(hashtextextended(yo::text, 0));
    if (select count(*) from privado.dispositivos_push d where d.usuario_id = yo and d.endpoint <> destino) >= 10 then
        raise exception 'Ya tienes los avisos activados en 10 dispositivos.';
    end if;
    insert into privado.dispositivos_push (usuario_id, endpoint)
        values (yo, destino)
        on conflict (endpoint) do update set usuario_id = excluded.usuario_id;
end $$;

revoke all on function public.activar_push_android(text) from public, anon, authenticated;
grant execute on function public.activar_push_android(text) to authenticated;
commit;
