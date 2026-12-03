-- Auditoría 360 (docs/audit-360/FINDINGS.md):
-- H-03: cada invitación manda un correo; sin límite, una cuenta podía crear
--       temporadas e invitar a correos arbitrarios sin fin (spam y cuota de Resend).
-- H-05: la agenda (consulta más pesada bajo carga) calcula 4 columnas por fila.
--       Sus envoltorios públicos son SECURITY INVOKER y solo llaman a una
--       función cualificada; sin «set search_path» Postgres puede integrarlos
--       en la consulta y no guarda/restaura la configuración en cada fila
--       (-35 % de tiempo medido). Las funciones de privado (SECURITY DEFINER)
--       conservan su search_path vacío.
-- H-04: índices que faltaban para las claves ajenas de votos_mvp y cola_push
--       (al quitar un miembro o un dispositivo se recorría la tabla entera).
begin;

create index if not exists votos_mvp_por_votante on public.votos_mvp (temporada_id, votante);
create index if not exists votos_mvp_por_votado on public.votos_mvp (temporada_id, votado);
create index if not exists cola_push_por_dispositivo on privado.cola_push (dispositivo_id);

-- Hasta 5 temporadas nuevas al día por cuenta (un club crea una o dos por año).
-- H-07: p_id generado en la app hace idempotente el reintento tras perder la
-- respuesta (antes se creaba otra temporada). Sin p_id funciona como antes.
drop function public.crear_temporada(text, text, text, date, date, text);
drop function privado.crear_temporada(text, text, text, date, date, text);
create function privado.crear_temporada(p_nombre text, p_nombre_equipo text, p_sede text,
    p_fecha_inicio date, p_fecha_fin date, p_descripcion text, p_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_id uuid := coalesce(p_id, gen_random_uuid());
begin
    if auth.uid() is null then raise exception 'Inicia sesión.' using errcode = '42501'; end if;
    perform pg_advisory_xact_lock(hashtextextended('crear_temporada:' || auth.uid()::text, 0));
    if exists (select 1 from public.temporadas where id = v_id) then
        if exists (select 1 from public.miembros where temporada_id = v_id
            and usuario_id = auth.uid() and cargo = 'responsable') then
            return v_id; -- reintento de la misma creación
        end if;
        raise exception 'Temporada no válida.' using errcode = '23505';
    end if;
    if (select count(*) from public.miembros where usuario_id = auth.uid() and cargo = 'responsable'
        and incorporado_el > now() - interval '1 day') >= 5 then
        raise exception 'Has creado demasiadas temporadas hoy. Inténtalo mañana.' using errcode = '54000';
    end if;
    insert into public.temporadas(id, nombre, nombre_equipo, sede, fecha_inicio, fecha_fin, descripcion)
    values (v_id, btrim(p_nombre), btrim(p_nombre_equipo), btrim(p_sede), p_fecha_inicio, p_fecha_fin, p_descripcion);
    insert into public.miembros(temporada_id, usuario_id, cargo) values (v_id, auth.uid(), 'responsable');
    return v_id;
end;
$$;
create function public.crear_temporada(p_nombre text, p_nombre_equipo text, p_sede text,
    p_fecha_inicio date, p_fecha_fin date, p_descripcion text, p_id uuid default null)
returns uuid language sql set search_path = '' as $$
    select privado.crear_temporada(p_nombre, p_nombre_equipo, p_sede, p_fecha_inicio, p_fecha_fin, p_descripcion, p_id)
$$;
revoke all on function privado.crear_temporada(text, text, text, date, date, text, uuid),
    public.crear_temporada(text, text, text, date, date, text, uuid) from public, anon, authenticated;
grant execute on function privado.crear_temporada(text, text, text, date, date, text, uuid),
    public.crear_temporada(text, text, text, date, date, text, uuid) to authenticated;

-- Hasta 40 invitaciones al día por temporada (una plantilla entera y margen).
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
    perform pg_advisory_xact_lock(hashtextextended('crear_invitacion:' || p_temporada::text, 0));
    if (select count(*) from public.invitaciones where temporada_id = p_temporada
        and creada_el > now() - interval '1 day') >= 40 then
        raise exception 'Has enviado demasiadas invitaciones hoy. Inténtalo mañana.' using errcode = '54000';
    end if;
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

create or replace function public.lista_convocados(public.actividades) returns uuid[]
language sql stable as $$ select privado.lista_convocados($1.temporada_id, $1.id) $$;
create or replace function public.lista_espera(public.actividades) returns uuid[]
language sql stable as $$ select privado.lista_espera($1.temporada_id, $1.id) $$;
create or replace function public.mvp_partido(public.actividades) returns uuid[]
language sql stable as $$ select privado.mvp_partido($1.temporada_id, $1.id) $$;
create or replace function public.titulares_partido(public.actividades) returns jsonb
language sql stable as $$ select privado.titulares_partido($1.temporada_id, $1.id) $$;

commit;
