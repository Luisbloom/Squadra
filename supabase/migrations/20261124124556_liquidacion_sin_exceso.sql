-- Un pago no puede superar lo que debe quien paga ni lo que le falta por cobrar
-- a quien cobra. exigir_parte bloquea la temporada, así que si los dos marcan el
-- mismo pago a la vez, el segundo ya ve el saldo a cero y se rechaza.
create or replace function privado.registrar_transferencia(
    p_temporada uuid, p_id uuid, p_de uuid, p_a uuid, p_importe_centimos bigint
) returns uuid language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_parte(p_temporada, p_de, p_a);
    -- Repetir el envío con el mismo id no duplica el pago.
    if exists (select 1 from public.transferencias where id = p_id and temporada_id = p_temporada
        and de_id = p_de and a_id = p_a and importe_centimos = p_importe_centimos) then
        return p_id;
    end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if p_de = p_a then raise exception 'Quien paga y quien cobra deben ser distintos.'; end if;
    if (select count(*) from public.miembros where temporada_id = p_temporada and usuario_id in (p_de, p_a)) <> 2 then
        raise exception 'Quien paga y quien cobra deben ser miembros de la temporada.';
    end if;
    if exists (select 1 from public.saldos where temporada_id = p_temporada and (
        (usuario_id = p_de and saldo_centimos + p_importe_centimos > 0) or
        (usuario_id = p_a and saldo_centimos - p_importe_centimos < 0))) then
        raise exception 'Ese pago supera lo que queda pendiente.';
    end if;
    insert into public.transferencias(id, temporada_id, de_id, a_id, importe_centimos, registrada_por)
    values (p_id, p_temporada, p_de, p_a, p_importe_centimos, auth.uid());
    return p_id;
end;
$$;
revoke all on function privado.registrar_transferencia(uuid, uuid, uuid, uuid, bigint) from public, anon, authenticated;
grant execute on function privado.registrar_transferencia(uuid, uuid, uuid, uuid, bigint) to authenticated;
