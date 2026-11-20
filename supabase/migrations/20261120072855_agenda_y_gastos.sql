begin;

create table if not exists public.actividades (
    id uuid primary key,
    temporada_id uuid not null,
    autor_id uuid not null,
    titulo text not null check (btrim(titulo) <> ''),
    fecha date not null,
    hora_inicio time not null,
    hora_fin time check (hora_fin > hora_inicio),
    categoria text not null check (categoria in ('entrenamiento','partido','reunion','desplazamiento')),
    pabellon text,
    direccion text,
    hora_convocatoria time,
    notas text,
    notas_equipamiento text,
    foreign key (temporada_id, autor_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists agenda_por_dia on public.actividades (temporada_id, fecha, hora_inicio);
create index if not exists actividades_por_autor on public.actividades (temporada_id, autor_id);

create table if not exists public.gastos (
    id uuid primary key,
    temporada_id uuid not null,
    autor_id uuid not null,
    pagador_id uuid not null,
    concepto text not null check (btrim(concepto) <> ''),
    importe_centimos bigint not null check (importe_centimos > 0),
    fecha date not null,
    categoria text not null check (categoria in ('alquiler_pista','inscripcion','balones','transporte')),
    modalidad text not null check (modalidad in ('iguales','personalizado')),
    unique (temporada_id, id),
    foreign key (temporada_id, autor_id) references public.miembros (temporada_id, usuario_id),
    foreign key (temporada_id, pagador_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists gastos_por_pagador on public.gastos (temporada_id, pagador_id);
create index if not exists gastos_por_autor on public.gastos (temporada_id, autor_id);
create index if not exists gastos_por_fecha on public.gastos (temporada_id, fecha);

create table if not exists public.repartos (
    temporada_id uuid not null,
    gasto_id uuid not null,
    usuario_id uuid not null,
    orden integer not null check (orden >= 1),
    importe_centimos bigint not null check (importe_centimos >= 0),
    primary key (gasto_id, usuario_id),
    unique (gasto_id, orden),
    foreign key (temporada_id, gasto_id) references public.gastos (temporada_id, id) on delete cascade,
    foreign key (temporada_id, usuario_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists repartos_por_miembro on public.repartos (temporada_id, usuario_id);

alter table public.actividades enable row level security;
alter table public.gastos enable row level security;
alter table public.repartos enable row level security;
drop policy if exists leer_actividades on public.actividades;
create policy leer_actividades on public.actividades for select to authenticated using (privado.mi_rol(temporada_id) is not null);
drop policy if exists leer_gastos on public.gastos;
create policy leer_gastos on public.gastos for select to authenticated using (privado.mi_rol(temporada_id) is not null);
drop policy if exists leer_repartos on public.repartos;
create policy leer_repartos on public.repartos for select to authenticated using (privado.mi_rol(temporada_id) is not null);
revoke all on public.actividades, public.gastos, public.repartos from public, anon, authenticated;
grant select on public.actividades, public.gastos, public.repartos to authenticated;

create or replace function privado.validar_fechas_temporada()
returns trigger language plpgsql set search_path = '' as $$
begin
    if exists (select 1 from public.actividades where temporada_id = new.id
        and fecha not between new.fecha_inicio and new.fecha_fin) then
        raise exception 'Hay actividades fuera de las nuevas fechas de la temporada.';
    end if;
    return new;
end;
$$;
drop trigger if exists comprobar_fechas on public.temporadas;
create trigger comprobar_fechas before update of fecha_inicio, fecha_fin on public.temporadas
    for each row execute function privado.validar_fechas_temporada();
revoke all on function privado.validar_fechas_temporada() from public, anon, authenticated;

-- El cliente se suscribe a UPDATE de temporadas filtrando por id. Un número
-- nuevo cubre altas, cambios y bajas sin emitir datos de una actividad borrada.
-- Consultar actividades al suscribirse, al recibir el cambio y al reconectar.
create or replace function privado.notificar_agenda()
returns trigger language plpgsql set search_path = '' as $$
begin
    update public.temporadas set revision_agenda = revision_agenda + 1
    where id = case when tg_op = 'DELETE' then old.temporada_id else new.temporada_id end;
    return null;
end;
$$;
drop trigger if exists notificar_agenda on public.actividades;
create trigger notificar_agenda after insert or update or delete on public.actividades
    for each row execute function privado.notificar_agenda();
revoke all on function privado.notificar_agenda() from public, anon, authenticated;

do $$
begin
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'temporadas') then
        alter publication supabase_realtime add table public.temporadas;
    end if;
end;
$$;

create or replace function privado.guardar_actividad(
    p_temporada uuid, p_id uuid, p_editar boolean, p_titulo text, p_fecha date,
    p_hora_inicio time, p_hora_fin time, p_categoria text, p_pabellon text,
    p_direccion text, p_hora_convocatoria time, p_notas text, p_notas_equipamiento text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_autor uuid;
begin
    perform privado.exigir_escritura(p_temporada);
    select autor_id into v_autor from public.actividades where temporada_id = p_temporada and id = p_id;
    if p_editar is null then raise exception 'Indica si se crea o edita la actividad.'; end if;
    if p_editar and v_autor is null then raise exception 'La actividad ya no existe.'; end if;
    if not p_editar and v_autor is not null then
        if v_autor = auth.uid() then return p_id; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if not exists (select 1 from public.temporadas where id = p_temporada
        and p_fecha between fecha_inicio and fecha_fin) then
        raise exception 'La fecha de la actividad debe estar dentro de la temporada.';
    end if;
    if p_editar then
        perform privado.exigir_escritura(p_temporada, false, v_autor);
        update public.actividades set titulo = p_titulo, fecha = p_fecha, hora_inicio = p_hora_inicio,
            hora_fin = p_hora_fin, categoria = p_categoria, pabellon = p_pabellon, direccion = p_direccion,
            hora_convocatoria = p_hora_convocatoria, notas = p_notas, notas_equipamiento = p_notas_equipamiento
        where temporada_id = p_temporada and id = p_id;
    else
        insert into public.actividades(id, temporada_id, autor_id, titulo, fecha, hora_inicio, hora_fin,
            categoria, pabellon, direccion, hora_convocatoria, notas, notas_equipamiento)
        values (p_id, p_temporada, auth.uid(), p_titulo, p_fecha, p_hora_inicio, p_hora_fin,
            p_categoria, p_pabellon, p_direccion, p_hora_convocatoria, p_notas, p_notas_equipamiento);
    end if;
    return p_id;
end;
$$;

create or replace function privado.eliminar_actividad(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_autor uuid;
begin
    perform privado.exigir_escritura(p_temporada);
    select autor_id into v_autor from public.actividades where temporada_id = p_temporada and id = p_id;
    if not found then return; end if;
    perform privado.exigir_escritura(p_temporada, false, v_autor);
    delete from public.actividades where temporada_id = p_temporada and id = p_id;
end;
$$;

-- En reparto personalizado, p_importes sigue el mismo orden que p_participantes.
-- En reparto igual, pasar NULL. La posición persistida empieza en uno.
create or replace function privado.guardar_gasto(
    p_temporada uuid, p_id uuid, p_editar boolean, p_concepto text, p_importe_centimos bigint,
    p_fecha date, p_categoria text, p_pagador uuid, p_participantes uuid[], p_importes bigint[]
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
    v_autor uuid;
    v_cantidad integer := cardinality(p_participantes);
    v_modalidad text := case when p_importes is null then 'iguales' else 'personalizado' end;
begin
    perform privado.exigir_escritura(p_temporada);
    select autor_id into v_autor from public.gastos where temporada_id = p_temporada and id = p_id;
    if p_editar is null then raise exception 'Indica si se crea o edita el gasto.'; end if;
    if p_editar and v_autor is null then raise exception 'El gasto ya no existe.'; end if;
    if not p_editar and v_autor is not null then
        if v_autor = auth.uid() then return p_id; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if p_editar then perform privado.exigir_escritura(p_temporada, false, v_autor); end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if coalesce(v_cantidad,0) = 0 or array_ndims(p_participantes) <> 1 then
        raise exception 'Selecciona al menos un participante.';
    end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada
        and usuario_id = any(p_participantes)) <> v_cantidad then
        raise exception 'El reparto debe contener miembros distintos de esta temporada.';
    end if;
    if p_importes is not null and (array_ndims(p_importes) is distinct from 1
        or cardinality(p_importes) <> v_cantidad
        or exists (select 1 from unnest(p_importes) importe where importe is null or importe < 0)
        or (select sum(importe) from unnest(p_importes) importe) <> p_importe_centimos) then
        raise exception 'Los importes del reparto deben sumar exactamente el total.';
    end if;
    if p_editar then
        update public.gastos set concepto = p_concepto, importe_centimos = p_importe_centimos, fecha = p_fecha,
            categoria = p_categoria, pagador_id = p_pagador, modalidad = v_modalidad
        where temporada_id = p_temporada and id = p_id;
        delete from public.repartos where gasto_id = p_id;
    else
        insert into public.gastos(id, temporada_id, autor_id, concepto, importe_centimos, fecha, categoria, pagador_id, modalidad)
        values (p_id, p_temporada, auth.uid(), p_concepto, p_importe_centimos, p_fecha, p_categoria, p_pagador, v_modalidad);
    end if;
    insert into public.repartos(temporada_id, gasto_id, usuario_id, orden, importe_centimos)
    select p_temporada, p_id, persona, posicion,
        case when p_importes is not null then personalizado
             else p_importe_centimos / v_cantidad + case when posicion <= p_importe_centimos % v_cantidad then 1 else 0 end end
    from unnest(p_participantes, p_importes) with ordinality as lista(persona, personalizado, posicion);
    return p_id;
end;
$$;

create or replace function privado.eliminar_gasto(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_autor uuid;
begin
    perform privado.exigir_escritura(p_temporada);
    select autor_id into v_autor from public.gastos where temporada_id = p_temporada and id = p_id;
    if not found then return; end if;
    perform privado.exigir_escritura(p_temporada, false, v_autor);
    delete from public.gastos where temporada_id = p_temporada and id = p_id;
end;
$$;

-- Agregar ambos lados antes de unirlos evita multiplicar un pago por el número de repartos.
create or replace view public.saldos with (security_invoker = true) as
with pagos as (
    select temporada_id, pagador_id, sum(importe_centimos) as pagado from public.gastos group by temporada_id, pagador_id
), partes as (
    select temporada_id, usuario_id, sum(importe_centimos) as asignado from public.repartos group by temporada_id, usuario_id
)
select m.temporada_id, m.usuario_id, coalesce(p.pagado,0) as pagado_centimos, coalesce(r.asignado,0) as asignado_centimos,
    coalesce(p.pagado,0) - coalesce(r.asignado,0) as saldo_centimos
from public.miembros m
left join pagos p on p.temporada_id = m.temporada_id and p.pagador_id = m.usuario_id
left join partes r on r.temporada_id = m.temporada_id and r.usuario_id = m.usuario_id;
revoke all on public.saldos from public, anon, authenticated;
grant select on public.saldos to authenticated;

create or replace function public.guardar_actividad(p_temporada uuid, p_id uuid, p_editar boolean, p_titulo text, p_fecha date, p_hora_inicio time, p_hora_fin time, p_categoria text, p_pabellon text, p_direccion text, p_hora_convocatoria time, p_notas text, p_notas_equipamiento text)
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.guardar_actividad(p_temporada, p_id, p_editar, p_titulo, p_fecha, p_hora_inicio, p_hora_fin, p_categoria, p_pabellon, p_direccion, p_hora_convocatoria, p_notas, p_notas_equipamiento) $$;
revoke all on function privado.guardar_actividad(uuid, uuid, boolean, text, date, time, time, text, text, text, time, text, text), public.guardar_actividad(uuid, uuid, boolean, text, date, time, time, text, text, text, time, text, text) from public, anon, authenticated;
grant execute on function privado.guardar_actividad(uuid, uuid, boolean, text, date, time, time, text, text, text, time, text, text), public.guardar_actividad(uuid, uuid, boolean, text, date, time, time, text, text, text, time, text, text) to authenticated;

create or replace function public.eliminar_actividad(p_temporada uuid, p_id uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.eliminar_actividad(p_temporada, p_id) $$;
revoke all on function privado.eliminar_actividad(uuid, uuid), public.eliminar_actividad(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.eliminar_actividad(uuid, uuid), public.eliminar_actividad(uuid, uuid) to authenticated;

create or replace function public.guardar_gasto(p_temporada uuid, p_id uuid, p_editar boolean, p_concepto text, p_importe_centimos bigint, p_fecha date, p_categoria text, p_pagador uuid, p_participantes uuid[], p_importes bigint[])
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.guardar_gasto(p_temporada, p_id, p_editar, p_concepto, p_importe_centimos, p_fecha, p_categoria, p_pagador, p_participantes, p_importes) $$;
revoke all on function privado.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]), public.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]) from public, anon, authenticated;
grant execute on function privado.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]), public.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]) to authenticated;

create or replace function public.eliminar_gasto(p_temporada uuid, p_id uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.eliminar_gasto(p_temporada, p_id) $$;
revoke all on function privado.eliminar_gasto(uuid, uuid), public.eliminar_gasto(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.eliminar_gasto(uuid, uuid), public.eliminar_gasto(uuid, uuid) to authenticated;

commit;
