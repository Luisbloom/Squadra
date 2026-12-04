-- Acta del partido: resultado, y goles y asistencias de cada convocado.
-- El cuerpo técnico la puede corregir hasta que cierra la votación del MVP (24 h).
begin;

create table public.actas (
    actividad_id uuid primary key,
    temporada_id uuid not null,
    goles_favor smallint not null check (goles_favor between 0 and 99),
    goles_contra smallint not null check (goles_contra between 0 and 99),
    creada_el timestamptz not null default now(),
    voto_hasta timestamptz not null,
    foreign key (temporada_id, actividad_id) references public.actividades (temporada_id, id) on delete cascade
);

create table public.estadisticas_partido (
    actividad_id uuid not null references public.actas (actividad_id) on delete cascade,
    temporada_id uuid not null,
    usuario_id uuid not null,
    goles smallint not null default 0 check (goles between 0 and 99),
    asistencias smallint not null default 0 check (asistencias between 0 and 99),
    primary key (actividad_id, usuario_id),
    foreign key (temporada_id, usuario_id) references public.miembros (temporada_id, usuario_id) on delete cascade
);
create index estadisticas_por_miembro on public.estadisticas_partido (temporada_id, usuario_id);

alter table public.actas enable row level security;
alter table public.estadisticas_partido enable row level security;
create policy leer_actas on public.actas for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
create policy leer_estadisticas on public.estadisticas_partido for select to authenticated
    using (privado.mi_rol(temporada_id) is not null);
revoke all on public.actas, public.estadisticas_partido from public, anon, authenticated;
grant select on public.actas, public.estadisticas_partido to authenticated;

-- p_estadisticas: [{"usuario": uuid, "goles": n, "asistencias": n}, ...]
create function privado.guardar_acta(p_temporada uuid, p_partido uuid,
    p_goles_favor integer, p_goles_contra integer, p_estadisticas jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
    partido public.actividades%rowtype;
    cierre timestamptz;
    fila jsonb;
    jugador uuid;
    goles integer;
    asistencias integer;
    total_goles integer := 0;
    total_asistencias integer := 0;
begin
    perform privado.exigir_escritura(p_temporada);
    select * into partido from public.actividades where temporada_id=p_temporada and id=p_partido;
    if not found or partido.categoria <> 'partido' then
        raise exception 'El partido ya no está disponible.';
    end if;
    if (partido.fecha + partido.hora_inicio) at time zone 'Europe/Madrid' > now() then
        raise exception 'El acta se rellena cuando empieza el partido.';
    end if;
    if p_goles_favor is null or p_goles_contra is null
       or p_goles_favor not between 0 and 99 or p_goles_contra not between 0 and 99 then
        raise exception 'Indica un resultado entre 0 y 99.';
    end if;
    if jsonb_typeof(coalesce(p_estadisticas,'[]'::jsonb)) <> 'array' then
        raise exception 'Estadísticas no válidas.';
    end if;
    select voto_hasta into cierre from public.actas where actividad_id=p_partido;
    if cierre is not null and cierre <= now() then
        raise exception 'El acta ya está cerrada.';
    end if;

    insert into public.actas(actividad_id,temporada_id,goles_favor,goles_contra,voto_hasta)
        values (p_partido,p_temporada,p_goles_favor,p_goles_contra,now() + interval '24 hours')
        on conflict (actividad_id) do update
            set goles_favor=excluded.goles_favor, goles_contra=excluded.goles_contra;
    -- Con acta ya no entra nadie desde la lista de espera.
    update public.asistencias set espera=null where actividad_id=p_partido and espera is not null;
    delete from public.estadisticas_partido where actividad_id=p_partido;

    for fila in select * from jsonb_array_elements(coalesce(p_estadisticas,'[]'::jsonb)) loop
        begin
            jugador := (fila->>'usuario')::uuid;
            goles := coalesce((fila->>'goles')::integer, 0);
            asistencias := coalesce((fila->>'asistencias')::integer, 0);
        exception when others then
            raise exception 'Estadísticas no válidas.';
        end;
        if goles not between 0 and 99 or asistencias not between 0 and 99 then
            raise exception 'Estadísticas no válidas.';
        end if;
        if not exists (select 1 from public.asistencias
                       where actividad_id=p_partido and usuario_id=jugador and convocado) then
            raise exception 'Solo los convocados tienen estadísticas.';
        end if;
        if goles + asistencias > 0 then
            insert into public.estadisticas_partido(actividad_id,temporada_id,usuario_id,goles,asistencias)
                values (p_partido,p_temporada,jugador,goles,asistencias)
                on conflict (actividad_id,usuario_id) do update
                    set goles=excluded.goles, asistencias=excluded.asistencias;
        end if;
    end loop;

    select coalesce(sum(e.goles),0), coalesce(sum(e.asistencias),0)
        into total_goles, total_asistencias
        from public.estadisticas_partido e where e.actividad_id=p_partido;
    if total_goles > p_goles_favor or total_asistencias > p_goles_favor then
        raise exception 'Hay más goles o asistencias que goles a favor.';
    end if;
    update public.temporadas set revision_agenda=revision_agenda+1 where id=p_temporada;
end $$;

create function public.guardar_acta(p_temporada uuid, p_partido uuid,
    p_goles_favor integer, p_goles_contra integer, p_estadisticas jsonb default '[]')
returns void language sql security invoker set search_path = '' as $$
    select privado.guardar_acta(p_temporada,p_partido,p_goles_favor,p_goles_contra,p_estadisticas)
$$;

-- Con acta, la convocatoria y el partido quedan fijos: de ellos dependen el voto y las cartas.
create function privado.fijar_partido_con_acta() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
    if tg_table_name = 'asistencias' then
        if old.convocado is distinct from new.convocado
           and exists (select 1 from public.actas where actividad_id=new.actividad_id) then
            raise exception 'El partido ya tiene acta: la convocatoria no se puede cambiar.';
        end if;
    elsif (new.categoria is distinct from old.categoria or new.fecha is distinct from old.fecha
           or new.hora_inicio is distinct from old.hora_inicio)
          and exists (select 1 from public.actas where actividad_id=new.id) then
        raise exception 'El partido ya tiene acta: no se puede cambiar su tipo ni su horario.';
    end if;
    return new;
end $$;
create trigger fijar_convocatoria_con_acta before update of convocado on public.asistencias
    for each row execute function privado.fijar_partido_con_acta();
create trigger fijar_partido_con_acta before update of categoria, fecha, hora_inicio on public.actividades
    for each row execute function privado.fijar_partido_con_acta();

-- Si sale un miembro de un partido con acta, su plaza no se rellena.
create or replace function privado.rellenar_convocatoria(p_actividad uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
    libres integer;
begin
    if exists (select 1 from public.actas where actividad_id=p_actividad) then return; end if;
    select 14 - count(*) into libres from public.asistencias where actividad_id=p_actividad and convocado;
    if libres <= 0 then return; end if;
    update public.asistencias set convocado=true, espera=null
    where actividad_id=p_actividad and usuario_id in (
        select usuario_id from public.asistencias
        where actividad_id=p_actividad and espera is not null
        order by espera, usuario_id limit libres
    );
end $$;
revoke all on function privado.rellenar_convocatoria(uuid) from public, anon, authenticated;

-- Lo que la app necesita para pintar el acta junto al partido.
create function public.acta_partido(public.actividades) returns jsonb
language sql stable security invoker set search_path = '' as $$
    select jsonb_build_object(
        'goles_favor', a.goles_favor, 'goles_contra', a.goles_contra, 'voto_hasta', a.voto_hasta,
        'estadisticas', coalesce((select jsonb_object_agg(e.usuario_id, jsonb_build_object('goles', e.goles, 'asistencias', e.asistencias))
                                  from public.estadisticas_partido e where e.actividad_id=a.actividad_id), '{}'::jsonb))
    from public.actas a where a.actividad_id=$1.id
$$;

revoke all on function privado.guardar_acta(uuid,uuid,integer,integer,jsonb), public.guardar_acta(uuid,uuid,integer,integer,jsonb),
    privado.fijar_partido_con_acta(), public.acta_partido(public.actividades)
    from public, anon, authenticated;
grant execute on function privado.guardar_acta(uuid,uuid,integer,integer,jsonb), public.guardar_acta(uuid,uuid,integer,integer,jsonb),
    public.acta_partido(public.actividades)
    to authenticated;
commit;
