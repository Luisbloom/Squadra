-- Alineación: el puesto en el que juega cada miembro en la pista (null = banquillo).
-- Es distinto de su posición natural (`posicion`): un cierre puede jugar de ala.
alter table public.miembros
    add column if not exists puesto text check (puesto in ('portero','cierre','ala','pivot'));

-- Portero, cierre y pívot, uno cada uno; las dos alas se controlan en la función.
create unique index if not exists un_puesto_unico_por_temporada
    on public.miembros (temporada_id, puesto) where puesto in ('portero','cierre','pivot');

-- La alineación de partida es la que ya se veía: por posición natural y orden de alta.
with candidatos as (
    select temporada_id, usuario_id, posicion,
        row_number() over (partition by temporada_id, posicion order by incorporado_el, usuario_id) as orden
    from public.miembros
    where posicion is not null and cargo <> 'entrenador'
)
update public.miembros m set puesto = c.posicion
from candidatos c
where m.temporada_id = c.temporada_id and m.usuario_id = c.usuario_id
    and m.puesto is null
    and c.orden <= case c.posicion when 'ala' then 2 else 1 end
    and not exists (select 1 from public.miembros o where o.temporada_id = m.temporada_id and o.puesto is not null);

-- Cuántos caben en cada puesto: dos alas, uno en los demás.
create or replace function privado.plazas_puesto(p_puesto text)
returns integer language sql immutable set search_path = ''
as $$ select case p_puesto when 'ala' then 2 else 1 end $$;
revoke all on function privado.plazas_puesto(text) from public, anon, authenticated;

-- Pone a p_jugador en p_puesto (null = al banquillo). Con p_por, p_por deja ese
-- puesto y pasa al sitio que tenía p_jugador: un cambio con el banquillo o un
-- intercambio entre dos de la pista. Solo el responsable y los editores.
create or replace function privado.cambiar_alineacion(p_temporada uuid, p_jugador uuid, p_puesto text, p_por uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_jugador public.miembros%rowtype;
    v_por public.miembros%rowtype;
    v_origen text;
    v_ocupados integer;
begin
    -- Bloquea la temporada: dos cambios a la vez no pueden pasar de cinco en pista.
    perform privado.exigir_escritura(p_temporada);
    if p_puesto is not null and p_puesto not in ('portero','cierre','ala','pivot') then
        raise exception 'Elige portero, cierre, ala o pívot.';
    end if;
    select * into v_jugador from public.miembros where temporada_id = p_temporada and usuario_id = p_jugador;
    if not found then raise exception 'Selecciona otro miembro de la temporada.'; end if;
    if p_puesto is not null and v_jugador.cargo = 'entrenador' then
        raise exception 'El cuerpo técnico no juega en la pista.';
    end if;
    v_origen := v_jugador.puesto;
    if p_por is not null then
        select * into v_por from public.miembros where temporada_id = p_temporada and usuario_id = p_por;
        if not found or v_por.puesto is distinct from p_puesto or p_puesto is null then
            raise exception 'Ese jugador ya no está en ese puesto.';
        end if;
        if p_por = p_jugador then return; end if;
        -- Primero se libera el sitio del que entra, para no repetir un puesto único.
        update public.miembros set puesto = null where temporada_id = p_temporada and usuario_id = p_jugador;
        update public.miembros set puesto = v_origen where temporada_id = p_temporada and usuario_id = p_por;
    elsif p_puesto is not null then
        select count(*) into v_ocupados from public.miembros
        where temporada_id = p_temporada and puesto = p_puesto and usuario_id <> p_jugador;
        if v_ocupados >= privado.plazas_puesto(p_puesto) then
            raise exception 'Ese puesto ya está ocupado.';
        end if;
    end if;
    update public.miembros set puesto = p_puesto where temporada_id = p_temporada and usuario_id = p_jugador;
end;
$$;
revoke all on function privado.cambiar_alineacion(uuid, uuid, text, uuid) from public, anon, authenticated;

-- Rellena los puestos libres con suplentes de esa posición natural, por orden de alta.
create or replace function privado.completar_alineacion(p_temporada uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
    v_puesto text;
    v_libres integer;
    v_puestos integer := 0;
    v_jugador uuid;
begin
    perform privado.exigir_escritura(p_temporada);
    foreach v_puesto in array array['portero','cierre','ala','pivot'] loop
        select privado.plazas_puesto(v_puesto) - count(*) into v_libres
        from public.miembros where temporada_id = p_temporada and puesto = v_puesto;
        while v_libres > 0 loop
            select usuario_id into v_jugador from public.miembros
            where temporada_id = p_temporada and puesto is null and posicion = v_puesto and cargo <> 'entrenador'
            order by incorporado_el, usuario_id limit 1;
            exit when not found;
            update public.miembros set puesto = v_puesto where temporada_id = p_temporada and usuario_id = v_jugador;
            v_libres := v_libres - 1;
            v_puestos := v_puestos + 1;
        end loop;
    end loop;
    return v_puestos;
end;
$$;
revoke all on function privado.completar_alineacion(uuid) from public, anon, authenticated;

create or replace function public.cambiar_alineacion(p_temporada uuid, p_jugador uuid, p_puesto text, p_por uuid default null)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.cambiar_alineacion(p_temporada, p_jugador, p_puesto, p_por) $$;
create or replace function public.completar_alineacion(p_temporada uuid)
returns integer language sql volatile security invoker set search_path = ''
as $$ select privado.completar_alineacion(p_temporada) $$;
revoke all on function public.cambiar_alineacion(uuid, uuid, text, uuid), public.completar_alineacion(uuid)
    from public, anon, authenticated;
grant execute on function privado.cambiar_alineacion(uuid, uuid, text, uuid), public.cambiar_alineacion(uuid, uuid, text, uuid),
    privado.completar_alineacion(uuid), public.completar_alineacion(uuid) to authenticated;
