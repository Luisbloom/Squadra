begin;

create schema if not exists privado;
revoke all on schema privado from public, anon, authenticated;
grant usage on schema privado to authenticated;

create table if not exists public.perfiles (
    id uuid primary key references auth.users(id) on delete cascade,
    nombre_visible text not null check (length(btrim(nombre_visible)) between 1 and 100)
);

create table if not exists public.temporadas (
    id uuid primary key default gen_random_uuid(),
    nombre text not null check (btrim(nombre) <> ''),
    nombre_equipo text not null check (btrim(nombre_equipo) <> ''),
    sede text not null check (btrim(sede) <> ''),
    fecha_inicio date not null,
    fecha_fin date not null check (fecha_fin >= fecha_inicio),
    descripcion text,
    archivada_el timestamptz,
    revision_agenda bigint not null default 0
);

create table if not exists public.miembros (
    temporada_id uuid not null references public.temporadas(id),
    usuario_id uuid not null references public.perfiles(id),
    cargo text not null check (cargo in ('responsable','entrenador','capitan','jugador')),
    rol text generated always as (
        case cargo when 'responsable' then 'propietario' when 'jugador' then 'lector' else 'editor' end
    ) stored,
    incorporado_el timestamptz not null default now(),
    primary key (temporada_id, usuario_id)
);
create unique index if not exists un_responsable_por_temporada
    on public.miembros (temporada_id) where cargo = 'responsable';
create index if not exists miembros_por_usuario on public.miembros (usuario_id, temporada_id);

create table if not exists public.invitaciones (
    id uuid primary key default gen_random_uuid(),
    temporada_id uuid not null references public.temporadas(id),
    correo text not null check (correo = lower(btrim(correo)) and correo ~ '^[^@[:space:]]+@[^@[:space:]]+$'),
    cargo text not null check (cargo in ('entrenador','capitan','jugador')),
    codigo_hash bytea unique not null,
    creada_el timestamptz not null default now(),
    caduca_el timestamptz not null default (now() + interval '168 hours'),
    revocada_el timestamptz,
    usada_el timestamptz,
    usada_por uuid references public.perfiles(id),
    check ((usada_el is null) = (usada_por is null)),
    check (revocada_el is null or usada_el is null)
);
create index if not exists invitaciones_por_correo on public.invitaciones (temporada_id, correo);
create index if not exists invitaciones_por_usuario on public.invitaciones (usada_por) where usada_por is not null;

create or replace function privado.crear_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    insert into public.perfiles(id, nombre_visible)
    values (new.id, coalesce(nullif(left(btrim(new.raw_user_meta_data->>'nombre_visible'),100),''), 'Miembro'));
    return new;
end;
$$;
revoke all on function privado.crear_perfil() from public, anon, authenticated;
drop trigger if exists squadra_crear_perfil on auth.users;
create trigger squadra_crear_perfil after insert on auth.users
    for each row execute function privado.crear_perfil();

insert into public.perfiles(id, nombre_visible)
select id, coalesce(nullif(left(btrim(raw_user_meta_data->>'nombre_visible'),100),''), 'Miembro')
from auth.users on conflict (id) do nothing;

-- La consulta privada evita recursión al aplicar la propia política de miembros.
create or replace function privado.mi_rol(p_temporada uuid)
returns text language sql stable security definer set search_path = '' as $$
    select rol from public.miembros where temporada_id = p_temporada and usuario_id = (select auth.uid())
$$;
revoke all on function privado.mi_rol(uuid) from public, anon, authenticated;
grant execute on function privado.mi_rol(uuid) to authenticated;

alter table public.perfiles enable row level security;
alter table public.temporadas enable row level security;
alter table public.miembros enable row level security;
alter table public.invitaciones enable row level security;

drop policy if exists leer_temporadas on public.temporadas;
create policy leer_temporadas on public.temporadas for select to authenticated
    using (privado.mi_rol(id) is not null);
drop policy if exists leer_miembros on public.miembros;
create policy leer_miembros on public.miembros for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
drop policy if exists leer_perfiles on public.perfiles;
create policy leer_perfiles on public.perfiles for select to authenticated
    using (id = (select auth.uid()) or exists (
        select 1 from public.miembros m where m.usuario_id = perfiles.id
    ));
drop policy if exists editar_mi_perfil on public.perfiles;
create policy editar_mi_perfil on public.perfiles for update to authenticated
    using (id = (select auth.uid())) with check (id = (select auth.uid()));
drop policy if exists gestionar_invitaciones on public.invitaciones;
create policy gestionar_invitaciones on public.invitaciones for select to authenticated
    using (privado.mi_rol(temporada_id) = 'propietario');

revoke all on public.perfiles, public.temporadas, public.miembros, public.invitaciones from public, anon, authenticated;
grant select on public.perfiles, public.temporadas, public.miembros to authenticated;
grant update (nombre_visible) on public.perfiles to authenticated;
grant select (id, temporada_id, correo, cargo, creada_el, caduca_el, revocada_el, usada_el, usada_por)
    on public.invitaciones to authenticated;

create or replace view public.estado_invitaciones with (security_invoker = true) as
select id, temporada_id, correo, cargo, creada_el, caduca_el, usada_el, revocada_el,
    case when usada_el is not null then 'aceptada' when revocada_el is not null then 'revocada'
         when caduca_el <= now() then 'caducada' else 'pendiente' end as estado
from public.invitaciones;
revoke all on public.estado_invitaciones from public, anon, authenticated;
grant select on public.estado_invitaciones to authenticated;

-- Todas las escrituras toman el mismo bloqueo antes de comprobar estado y permisos.
-- Así se ordenan también las ediciones concurrentes, el archivado y las bajadas de rol.
create or replace function privado.exigir_escritura(
    p_temporada uuid, p_solo_propietario boolean default false,
    p_autor uuid default null, p_admite_archivada boolean default false
) returns void language plpgsql security definer set search_path = '' as $$
declare
    v_archivada timestamptz;
    v_rol text;
begin
    if privado.mi_rol(p_temporada) is null then
        raise exception 'No perteneces a esta temporada.' using errcode = '42501';
    end if;
    select archivada_el into v_archivada from public.temporadas where id = p_temporada for update;
    select rol into v_rol from public.miembros where temporada_id = p_temporada and usuario_id = auth.uid();
    if v_archivada is not null and not p_admite_archivada then
        raise exception 'La temporada está archivada.';
    end if;
    if v_rol = 'propietario' then return; end if;
    if v_rol is distinct from 'editor' or p_solo_propietario or (p_autor is not null and p_autor <> auth.uid()) then
        raise exception 'No tienes permiso para esta operación.' using errcode = '42501';
    end if;
end;
$$;
revoke all on function privado.exigir_escritura(uuid, boolean, uuid, boolean) from public, anon, authenticated;

create or replace function privado.crear_temporada(
    p_nombre text, p_nombre_equipo text, p_sede text, p_fecha_inicio date, p_fecha_fin date, p_descripcion text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_id uuid;
begin
    if auth.uid() is null then raise exception 'Inicia sesión.' using errcode = '42501'; end if;
    insert into public.temporadas(nombre, nombre_equipo, sede, fecha_inicio, fecha_fin, descripcion)
    values (btrim(p_nombre), btrim(p_nombre_equipo), btrim(p_sede), p_fecha_inicio, p_fecha_fin, p_descripcion)
    returning id into v_id;
    insert into public.miembros(temporada_id, usuario_id, cargo) values (v_id, auth.uid(), 'responsable');
    return v_id;
end;
$$;

create or replace function privado.editar_temporada(
    p_temporada uuid, p_nombre text, p_nombre_equipo text, p_sede text,
    p_fecha_inicio date, p_fecha_fin date, p_descripcion text
) returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    update public.temporadas set nombre = btrim(p_nombre), nombre_equipo = btrim(p_nombre_equipo),
        sede = btrim(p_sede), fecha_inicio = p_fecha_inicio, fecha_fin = p_fecha_fin, descripcion = p_descripcion
    where id = p_temporada;
end;
$$;

create or replace function privado.archivar_temporada(p_temporada uuid, p_archivar boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
    if p_archivar is null then raise exception 'Indica si se archiva o reactiva la temporada.'; end if;
    perform privado.exigir_escritura(p_temporada, true, null, true);
    update public.temporadas set archivada_el = case when p_archivar then coalesce(archivada_el, now()) end
    where id = p_temporada;
end;
$$;

create or replace function privado.cambiar_cargo(p_temporada uuid, p_usuario uuid, p_cargo text)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if p_cargo not in ('entrenador','capitan','jugador') or p_cargo is null then
        raise exception 'Selecciona entrenador, capitán o jugador.';
    end if;
    update public.miembros set cargo = p_cargo
    where temporada_id = p_temporada and usuario_id = p_usuario and cargo <> 'responsable';
    if not found then raise exception 'Selecciona otro miembro de la temporada.'; end if;
end;
$$;

-- El cliente genera un UUID v4 seguro por envío y lo reutiliza si pierde la respuesta.
-- Solo se persiste su huella. El dueño comparte el código original.
create or replace function privado.crear_invitacion(p_temporada uuid, p_correo text, p_cargo text, p_codigo uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_correo text := lower(btrim(p_correo));
    v_hash bytea := sha256(convert_to(p_codigo::text, 'UTF8'));
    v_id uuid;
begin
    perform privado.exigir_escritura(p_temporada, true);
    select id into v_id from public.invitaciones where temporada_id = p_temporada
        and codigo_hash = v_hash and correo = v_correo and cargo = p_cargo;
    if found then return v_id; end if;
    if exists (select 1 from public.miembros m join auth.users u on u.id = m.usuario_id
        where m.temporada_id = p_temporada and lower(u.email) = v_correo) then
        raise exception 'Esta cuenta ya pertenece al equipo.';
    end if;
    if exists (select 1 from public.invitaciones where temporada_id = p_temporada and correo = v_correo
        and usada_el is null and revocada_el is null and caduca_el > clock_timestamp()) then
        raise exception 'Ya existe una invitación pendiente para ese correo.';
    end if;
    insert into public.invitaciones(temporada_id, correo, cargo, codigo_hash)
    values (p_temporada, v_correo, p_cargo, v_hash) returning id into v_id;
    return v_id;
end;
$$;

create or replace function privado.revocar_invitacion(p_temporada uuid, p_invitacion uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    update public.invitaciones set revocada_el = coalesce(revocada_el, clock_timestamp())
    where id = p_invitacion and temporada_id = p_temporada and usada_el is null and caduca_el > clock_timestamp();
    if not found then raise exception 'La invitación ya no está pendiente.'; end if;
end;
$$;

create or replace function privado.aceptar_invitacion(p_codigo uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_inv public.invitaciones%rowtype;
    v_archivada timestamptz;
    v_correo text;
begin
    select lower(email) into v_correo from auth.users where id = auth.uid() and email_confirmed_at is not null;
    if v_correo is null then raise exception 'Inicia sesión con un correo confirmado.' using errcode = '42501'; end if;
    select * into v_inv from public.invitaciones where codigo_hash = sha256(convert_to(p_codigo::text, 'UTF8'));
    if not found then raise exception 'Código de invitación desconocido.'; end if;
    select archivada_el into v_archivada from public.temporadas where id = v_inv.temporada_id for update;
    select * into strict v_inv from public.invitaciones where id = v_inv.id for update;
    if v_inv.usada_por = auth.uid() then return v_inv.temporada_id; end if;
    if v_inv.correo <> v_correo then raise exception 'La invitación pertenece a otra cuenta.' using errcode = '42501'; end if;
    if v_inv.revocada_el is not null then raise exception 'La invitación está revocada.'; end if;
    if v_inv.usada_el is not null then raise exception 'La invitación ya está usada.'; end if;
    if v_inv.caduca_el <= clock_timestamp() then raise exception 'La invitación ha caducado.'; end if;
    if v_archivada is not null then raise exception 'La temporada está archivada.'; end if;
    insert into public.miembros(temporada_id, usuario_id, cargo) values (v_inv.temporada_id, auth.uid(), v_inv.cargo)
    on conflict (temporada_id, usuario_id) do nothing;
    update public.invitaciones set usada_el = clock_timestamp(), usada_por = auth.uid() where id = v_inv.id;
    return v_inv.temporada_id;
end;
$$;

-- Puntos de entrada para PostgREST.
create or replace function public.crear_temporada(p_nombre text, p_nombre_equipo text, p_sede text, p_fecha_inicio date, p_fecha_fin date, p_descripcion text)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.crear_temporada(p_nombre, p_nombre_equipo, p_sede, p_fecha_inicio, p_fecha_fin, p_descripcion) $$;
revoke all on function privado.crear_temporada(text, text, text, date, date, text), public.crear_temporada(text, text, text, date, date, text) from public, anon, authenticated;
grant execute on function privado.crear_temporada(text, text, text, date, date, text), public.crear_temporada(text, text, text, date, date, text) to authenticated;

create or replace function public.editar_temporada(p_temporada uuid, p_nombre text, p_nombre_equipo text, p_sede text, p_fecha_inicio date, p_fecha_fin date, p_descripcion text)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.editar_temporada(p_temporada, p_nombre, p_nombre_equipo, p_sede, p_fecha_inicio, p_fecha_fin, p_descripcion) $$;
revoke all on function privado.editar_temporada(uuid, text, text, text, date, date, text), public.editar_temporada(uuid, text, text, text, date, date, text) from public, anon, authenticated;
grant execute on function privado.editar_temporada(uuid, text, text, text, date, date, text), public.editar_temporada(uuid, text, text, text, date, date, text) to authenticated;

create or replace function public.archivar_temporada(p_temporada uuid, p_archivar boolean)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.archivar_temporada(p_temporada, p_archivar) $$;
revoke all on function privado.archivar_temporada(uuid, boolean), public.archivar_temporada(uuid, boolean) from public, anon, authenticated;
grant execute on function privado.archivar_temporada(uuid, boolean), public.archivar_temporada(uuid, boolean) to authenticated;

create or replace function public.cambiar_cargo(p_temporada uuid, p_usuario uuid, p_cargo text)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.cambiar_cargo(p_temporada, p_usuario, p_cargo) $$;
revoke all on function privado.cambiar_cargo(uuid, uuid, text), public.cambiar_cargo(uuid, uuid, text) from public, anon, authenticated;
grant execute on function privado.cambiar_cargo(uuid, uuid, text), public.cambiar_cargo(uuid, uuid, text) to authenticated;

create or replace function public.crear_invitacion(p_temporada uuid, p_correo text, p_cargo text, p_codigo uuid)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.crear_invitacion(p_temporada, p_correo, p_cargo, p_codigo) $$;
revoke all on function privado.crear_invitacion(uuid, text, text, uuid), public.crear_invitacion(uuid, text, text, uuid) from public, anon, authenticated;
grant execute on function privado.crear_invitacion(uuid, text, text, uuid), public.crear_invitacion(uuid, text, text, uuid) to authenticated;

create or replace function public.revocar_invitacion(p_temporada uuid, p_invitacion uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.revocar_invitacion(p_temporada, p_invitacion) $$;
revoke all on function privado.revocar_invitacion(uuid, uuid), public.revocar_invitacion(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.revocar_invitacion(uuid, uuid), public.revocar_invitacion(uuid, uuid) to authenticated;

create or replace function public.aceptar_invitacion(p_codigo uuid)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.aceptar_invitacion(p_codigo) $$;
revoke all on function privado.aceptar_invitacion(uuid), public.aceptar_invitacion(uuid) from public, anon, authenticated;
grant execute on function privado.aceptar_invitacion(uuid), public.aceptar_invitacion(uuid) to authenticated;

commit;
