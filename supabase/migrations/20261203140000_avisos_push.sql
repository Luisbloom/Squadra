-- Avisos push en el navegador (Web Push con VAPID). La base de datos decide qué
-- avisar y lo deja en una cola; cada minuto, si hay trabajo, llama a la Edge
-- Function «push», que cifra y entrega. Nada sale hacia quien no lo activó.
begin;

create table privado.config_push (
    unica boolean primary key default true check (unica),
    clave_publica text not null check (clave_publica ~ '^[A-Za-z0-9_-]{87}$')
);

create table privado.dispositivos_push (
    id uuid primary key default gen_random_uuid(),
    usuario_id uuid not null references auth.users on delete cascade,
    endpoint text not null unique,
    p256dh text not null check (p256dh ~ '^[A-Za-z0-9_-]{87}$'),
    auth text not null check (auth ~ '^[A-Za-z0-9_-]{22}$'),
    creado_el timestamptz not null default now()
);
create index dispositivos_por_usuario on privado.dispositivos_push (usuario_id);

create table privado.cola_push (
    id bigint generated always as identity primary key,
    dispositivo_id uuid not null references privado.dispositivos_push on delete cascade,
    titulo text not null,
    cuerpo text not null,
    ruta text not null,
    creado_el timestamptz not null default now(),
    intentos integer not null default 0,
    disponible_el timestamptz not null default now(),
    reserva uuid
);
create index cola_push_pendiente on privado.cola_push (disponible_el, id);

-- Un aviso con clave se manda una sola vez a cada persona.
create table privado.avisos_enviados (
    usuario_id uuid not null references auth.users on delete cascade,
    clave text not null,
    enviado_el timestamptz not null default now(),
    primary key (usuario_id, clave)
);
revoke all on privado.config_push, privado.dispositivos_push, privado.cola_push, privado.avisos_enviados
    from public, anon, authenticated;

-- Activar y desactivar desde la app ------------------------------------------

create function public.clave_push() returns text
language sql stable security definer set search_path = '' as $$
    select clave_publica from privado.config_push
$$;

create function public.activar_push(p_endpoint text, p_p256dh text, p_auth text) returns void
language plpgsql security definer set search_path = '' as $$
declare
    yo uuid := auth.uid();
begin
    if yo is null then raise exception 'Inicia sesión.' using errcode = '42501'; end if;
    if p_endpoint is null or length(p_endpoint) > 2048 or p_endpoint !~
        '^https://(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+\.push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)/[A-Za-z0-9_~./:%?&=-]+$' then
        raise exception 'Este navegador usa un servicio de avisos no admitido.';
    end if;
    if p_p256dh !~ '^[A-Za-z0-9_-]{87}$' or p_auth !~ '^[A-Za-z0-9_-]{22}$' then
        raise exception 'Suscripción de avisos no válida.';
    end if;
    perform pg_advisory_xact_lock(hashtextextended(yo::text, 0));
    if (select count(*) from privado.dispositivos_push where usuario_id = yo and endpoint <> p_endpoint) >= 10 then
        raise exception 'Ya tienes los avisos activados en 10 dispositivos.';
    end if;
    -- Si el navegador cambia de cuenta, el dispositivo pasa a la nueva.
    insert into privado.dispositivos_push (usuario_id, endpoint, p256dh, auth)
        values (yo, p_endpoint, p_p256dh, p_auth)
        on conflict (endpoint) do update
            set usuario_id = excluded.usuario_id, p256dh = excluded.p256dh, auth = excluded.auth;
end $$;

create function public.desactivar_push(p_endpoint text) returns void
language sql security definer set search_path = '' as $$
    delete from privado.dispositivos_push where endpoint = p_endpoint and usuario_id = auth.uid()
$$;

create function public.push_activo(p_endpoint text) returns boolean
language sql stable security definer set search_path = '' as $$
    select exists (select 1 from privado.dispositivos_push where endpoint = p_endpoint and usuario_id = auth.uid())
$$;

-- Encolar --------------------------------------------------------------------

create function privado.avisar(p_usuario uuid, p_titulo text, p_cuerpo text, p_ruta text, p_clave text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
    if not exists (select 1 from privado.dispositivos_push where usuario_id = p_usuario) then return; end if;
    if p_clave is not null then
        insert into privado.avisos_enviados (usuario_id, clave) values (p_usuario, p_clave)
            on conflict do nothing;
        if not found then return; end if;
    end if;
    insert into privado.cola_push (dispositivo_id, titulo, cuerpo, ruta)
        select id, left(p_titulo, 120), left(p_cuerpo, 300), p_ruta
        from privado.dispositivos_push where usuario_id = p_usuario;
end $$;

create function privado.fecha_partido(p_fecha date, p_hora time) returns text
language sql immutable set search_path = '' as $$
    select to_char(p_fecha, 'DD/MM') || ' a las ' || to_char(p_hora, 'HH24:MI')
$$;

-- «Has entrado en la convocatoria», cuando no lo hace uno mismo.
create function privado.avisar_convocado() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
    p public.actividades%rowtype;
begin
    if new.usuario_id = auth.uid() then return null; end if;
    select * into p from public.actividades where id = new.actividad_id;
    if not found or p.categoria <> 'partido'
       or (p.fecha + p.hora_inicio) at time zone 'Europe/Madrid' < now() then return null; end if;
    perform privado.avisar(new.usuario_id, 'Estás convocado: ' || p.titulo,
        'Has entrado en la convocatoria del ' || privado.fecha_partido(p.fecha, p.hora_inicio) || '.',
        '/temporada/' || p.temporada_id || '/agenda');
    return null;
end $$;
create trigger avisar_convocado after update of convocado on public.asistencias for each row
    when (new.convocado and not old.convocado) execute function privado.avisar_convocado();

-- «Eres el 1.º en la lista de espera», una vez por partido.
create function privado.avisar_primero_en_espera() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
    partido uuid;
    primero uuid;
    p public.actividades%rowtype;
begin
    for partido in select distinct actividad_id from nuevas loop
        select usuario_id into primero from public.asistencias
            where actividad_id = partido and espera is not null order by espera, usuario_id limit 1;
        continue when primero is null;
        if primero = auth.uid() then
            -- Se ha puesto él mismo el primero: no hace falta avisarle, ni después.
            insert into privado.avisos_enviados (usuario_id, clave) values (primero, 'primero-' || partido)
                on conflict do nothing;
            continue;
        end if;
        select * into p from public.actividades where id = partido;
        continue when (p.fecha + p.hora_inicio) at time zone 'Europe/Madrid' < now();
        perform privado.avisar(primero, 'Eres el 1.º en la lista de espera',
            p.titulo || ' (' || privado.fecha_partido(p.fecha, p.hora_inicio) || '): si alguien se da de baja, entras tú.',
            '/temporada/' || p.temporada_id || '/agenda', 'primero-' || partido);
    end loop;
    return null;
end $$;
create trigger avisar_primero_en_espera after update on public.asistencias
    referencing new table as nuevas for each statement execute function privado.avisar_primero_en_espera();

-- La víspera de cada partido, a los convocados.
create function privado.avisar_visperas() returns void
language plpgsql security definer set search_path = '' as $$
declare
    fila record;
    manana date := (now() at time zone 'Europe/Madrid')::date + 1;
begin
    for fila in
        select s.usuario_id, p.id, p.titulo, p.temporada_id, p.hora_inicio, p.pabellon, p.hora_convocatoria
        from public.actividades p join public.asistencias s on s.actividad_id = p.id and s.convocado
        join public.temporadas t on t.id = p.temporada_id and t.archivada_el is null
        where p.categoria = 'partido' and p.fecha = manana
    loop
        perform privado.avisar(fila.usuario_id, 'Mañana: ' || fila.titulo,
            'A las ' || to_char(fila.hora_inicio, 'HH24:MI')
                || coalesce(' en ' || fila.pabellon, '')
                || coalesce('. Convocatoria a las ' || to_char(fila.hora_convocatoria, 'HH24:MI'), '') || '.',
            '/temporada/' || fila.temporada_id || '/agenda', 'vispera-' || fila.id);
    end loop;
end $$;

-- Entrega --------------------------------------------------------------------

-- La URL de las funciones es la que ya usa el cron de los recordatorios.
create function privado.url_funciones() returns text
language sql stable security definer set search_path = '' as $$
    select substring(command from 'url := ''([^'']+)/recordatorios''')
    from cron.job where jobname = 'squadra-recordatorios'
$$;

create function privado.despachar_push() returns void
language plpgsql security definer set search_path = '' as $$
declare
    url text := privado.url_funciones();
begin
    if url is null or not exists (select 1 from privado.cola_push where disponible_el <= now()) then return; end if;
    perform net.http_post(
        url := url || '/push',
        headers := jsonb_build_object('Content-Type', 'application/json',
            'x-squadra-cron', (select decrypted_secret from vault.decrypted_secrets where name = 'squadra_recordatorios')),
        timeout_milliseconds := 60000,
        body := '{}'::jsonb);
end $$;

create function public.reservar_push()
returns table (id bigint, reserva uuid, endpoint text, p256dh text, auth text, titulo text, cuerpo text, ruta text)
language plpgsql security definer set search_path = '' as $$
begin
    -- Lo que no se pudo entregar en un día ya no sirve.
    delete from privado.cola_push c where c.creado_el < now() - interval '1 day'
        or (c.intentos >= 8 and c.disponible_el <= now());
    return query
    with libres as (
        select c.id from privado.cola_push c where c.disponible_el <= now()
        order by c.disponible_el, c.id limit 50 for update skip locked
    ), reservadas as (
        update privado.cola_push c set intentos = c.intentos + 1, reserva = gen_random_uuid(),
            disponible_el = now() + interval '2 minutes'
        from libres where c.id = libres.id
        returning c.id, c.reserva, c.dispositivo_id, c.titulo, c.cuerpo, c.ruta
    )
    select r.id, r.reserva, d.endpoint, d.p256dh, d.auth, r.titulo, r.cuerpo, r.ruta
    from reservadas r join privado.dispositivos_push d on d.id = r.dispositivo_id;
end $$;

create function public.finalizar_push(p_id bigint, p_reserva uuid, p_codigo integer) returns void
language plpgsql security definer set search_path = '' as $$
declare
    item privado.cola_push%rowtype;
begin
    select * into item from privado.cola_push where id = p_id and reserva = p_reserva for update;
    if not found then return; end if;
    if p_codigo in (404, 410) then
        -- El navegador retiró la suscripción: se borra el dispositivo.
        delete from privado.dispositivos_push where id = item.dispositivo_id;
    elsif p_codigo between 200 and 299 then
        delete from privado.cola_push where id = p_id;
    else
        update privado.cola_push set reserva = null,
            disponible_el = now() + make_interval(mins => least(240, 1 << item.intentos))
        where id = p_id;
    end if;
end $$;

revoke all on function public.clave_push(), public.activar_push(text,text,text), public.desactivar_push(text),
    public.push_activo(text), privado.avisar(uuid,text,text,text,text), privado.fecha_partido(date,time),
    privado.avisar_convocado(), privado.avisar_primero_en_espera(), privado.avisar_visperas(),
    privado.url_funciones(), privado.despachar_push(), public.reservar_push(), public.finalizar_push(bigint,uuid,integer)
    from public, anon, authenticated;
grant execute on function public.clave_push(), public.activar_push(text,text,text), public.desactivar_push(text),
    public.push_activo(text) to authenticated;
grant execute on function public.reservar_push(), public.finalizar_push(bigint,uuid,integer) to service_role;

select cron.schedule('squadra-push', '* * * * *', 'select privado.despachar_push()');
-- 17:00 UTC: las 18:00 en invierno y las 19:00 en verano en Madrid.
select cron.schedule('squadra-visperas', '0 17 * * *', 'select privado.avisar_visperas()');
commit;
