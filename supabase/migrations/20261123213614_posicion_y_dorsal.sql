-- Posición en la pista y dorsal de cada miembro, para colocar las cartas en la plantilla.
alter table public.miembros
    add column if not exists posicion text check (posicion in ('portero','cierre','ala','pivot')),
    add column if not exists dorsal smallint check (dorsal between 1 and 99);
create unique index if not exists un_dorsal_por_temporada
    on public.miembros (temporada_id, dorsal) where dorsal is not null;

-- El responsable edita la ficha de cualquiera; cada miembro, la suya.
create or replace function privado.cambiar_ficha(p_temporada uuid, p_usuario uuid, p_posicion text, p_dorsal smallint)
returns void language plpgsql security definer set search_path = '' as $$
begin
    if p_usuario is distinct from auth.uid() then
        perform privado.exigir_escritura(p_temporada, true);
    else
        if privado.mi_rol(p_temporada) is null then
            raise exception 'No perteneces a esta temporada.' using errcode = '42501';
        end if;
        perform 1 from public.temporadas where id = p_temporada and archivada_el is null for update;
        if not found then raise exception 'La temporada está archivada.'; end if;
    end if;
    if p_posicion is not null and p_posicion not in ('portero','cierre','ala','pivot') then
        raise exception 'Elige portero, cierre, ala o pívot.';
    end if;
    if p_dorsal is not null and (p_dorsal < 1 or p_dorsal > 99) then
        raise exception 'El dorsal va del 1 al 99.';
    end if;
    if p_dorsal is not null and exists (select 1 from public.miembros where temporada_id = p_temporada
        and dorsal = p_dorsal and usuario_id <> p_usuario) then
        raise exception 'Ese dorsal ya lo lleva otro miembro.';
    end if;
    update public.miembros set posicion = p_posicion, dorsal = p_dorsal
    where temporada_id = p_temporada and usuario_id = p_usuario;
    if not found then raise exception 'Selecciona otro miembro de la temporada.'; end if;
end;
$$;
revoke all on function privado.cambiar_ficha(uuid, uuid, text, smallint) from public, anon, authenticated;

create or replace function public.cambiar_ficha(p_temporada uuid, p_usuario uuid, p_posicion text, p_dorsal smallint)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.cambiar_ficha(p_temporada, p_usuario, p_posicion, p_dorsal) $$;
revoke all on function public.cambiar_ficha(uuid, uuid, text, smallint) from public, anon, authenticated;
grant execute on function privado.cambiar_ficha(uuid, uuid, text, smallint), public.cambiar_ficha(uuid, uuid, text, smallint) to authenticated;
