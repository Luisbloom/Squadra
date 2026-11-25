-- «Quién paga a quién» propone pagos que pueden ser menores que lo que se
-- deben dos personas (quien debe 40 € puede pagar 30 a uno y 10 a otro). Lo
-- que nunca se permite es pagar más de lo pendiente.
create or replace function privado.registrar_pago(
    p_temporada uuid, p_id uuid, p_de uuid, p_a uuid, p_importe_centimos bigint, p_metodo text
) returns text language plpgsql security definer set search_path = '' as $$
declare
    v_previo public.pagos;
    v_justo bigint;
begin
    perform privado.exigir_miembro(p_temporada);
    select * into v_previo from public.pagos where id = p_id;
    if found then
        if v_previo.registrado_por = auth.uid() and v_previo.temporada_id = p_temporada then return v_previo.estado; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    if auth.uid() not in (p_de, p_a) then
        raise exception 'Solo quien paga o quien cobra puede apuntar un pago.' using errcode = '42501';
    end if;
    if p_de = p_a then raise exception 'Elige a otra persona.'; end if;
    if p_metodo is null or p_metodo not in ('bizum','efectivo','transferencia') then
        raise exception 'Elige cómo se ha pagado.';
    end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada and usuario_id in (p_de, p_a)) <> 2 then
        raise exception 'Las dos personas deben ser de esta temporada.';
    end if;
    v_justo := least(-privado.saldo_efectivo(p_temporada, p_de), privado.saldo_efectivo(p_temporada, p_a));
    if v_justo <= 0 then raise exception 'No hay nada que pagar entre estas dos personas.'; end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 or p_importe_centimos > v_justo then
        raise exception 'El importe no puede pasar de lo pendiente.';
    end if;
    insert into public.pagos(id, temporada_id, de_id, a_id, importe_centimos, metodo, estado,
        registrado_por, resuelto_por, resuelto_el)
    values (p_id, p_temporada, p_de, p_a, p_importe_centimos, p_metodo,
        case when auth.uid() = p_a then 'confirmado' else 'pendiente' end, auth.uid(),
        case when auth.uid() = p_a then auth.uid() end, case when auth.uid() = p_a then now() end);
    return case when auth.uid() = p_a then 'confirmado' else 'pendiente' end;
end;
$$;
