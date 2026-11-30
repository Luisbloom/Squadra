begin;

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
    if p_editar is distinct from false then
        raise exception 'Los gastos registrados son de consulta.';
    end if;
    select autor_id into v_autor from public.gastos where temporada_id = p_temporada and id = p_id;
    if found then
        if v_autor = auth.uid() then return p_id; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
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
    insert into public.gastos(id, temporada_id, autor_id, concepto, importe_centimos, fecha, categoria, pagador_id, modalidad)
    values (p_id, p_temporada, auth.uid(), p_concepto, p_importe_centimos, p_fecha, p_categoria, p_pagador, v_modalidad);
    insert into public.repartos(temporada_id, gasto_id, usuario_id, orden, importe_centimos)
    select p_temporada, p_id, persona, posicion,
        case when p_importes is not null then personalizado
             else p_importe_centimos / v_cantidad + case when posicion <= p_importe_centimos % v_cantidad then 1 else 0 end end
    from unnest(p_participantes, p_importes) with ordinality as lista(persona, personalizado, posicion);
    return p_id;
end;
$$;

create or replace function public.guardar_gasto(p_temporada uuid, p_id uuid, p_editar boolean, p_concepto text, p_importe_centimos bigint, p_fecha date, p_categoria text, p_pagador uuid, p_participantes uuid[], p_importes bigint[])
returns uuid language sql volatile security invoker set search_path = ''
as $$ select privado.guardar_gasto(p_temporada, p_id, p_editar, p_concepto, p_importe_centimos, p_fecha, p_categoria, p_pagador, p_participantes, p_importes) $$;
revoke all on function privado.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]), public.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]) from public, anon, authenticated;
grant execute on function privado.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]), public.guardar_gasto(uuid, uuid, boolean, text, bigint, date, text, uuid, uuid[], bigint[]) to authenticated;

commit;
