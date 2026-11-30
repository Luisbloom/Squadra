-- El responsable registra un reembolso ya entregado y el beneficiario confirma su recepción.
create or replace function privado.devolver(p_temporada uuid, p_id uuid, p_usuario uuid, p_importe_centimos bigint)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_caja record;
    v_debe bigint;
    v_nombre text;
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.salidas_caja where id = p_id) then
        if exists (select 1 from public.salidas_caja where id = p_id
            and temporada_id = p_temporada and autor_id = auth.uid()
            and beneficiario_id = p_usuario and importe_centimos = p_importe_centimos) then return; end if;
        raise exception 'El identificador ya está en uso.';
    end if;
    select s.saldo_centimos - coalesce((select sum(x.importe_centimos) from public.salidas_caja x
        where x.temporada_id = p_temporada and x.beneficiario_id = p_usuario
            and x.confirmada_el is null and x.anulada_el is null), 0)
    into v_debe from public.saldos s where s.temporada_id = p_temporada and s.usuario_id = p_usuario;
    if p_importe_centimos is null or p_importe_centimos <= 0 or p_importe_centimos > coalesce(v_debe, 0) then
        raise exception 'No se le puede devolver más de lo que se le debe.';
    end if;
    select * into v_caja from privado.resumen_caja(p_temporada);
    if p_importe_centimos > v_caja.ingresos_centimos - v_caja.salidas_centimos then
        raise exception 'No hay tanto dinero en la caja.';
    end if;
    select nombre_visible into v_nombre from public.perfiles where id = p_usuario;
    insert into public.salidas_caja(id, temporada_id, autor_id, concepto, importe_centimos, fecha, categoria, beneficiario_id)
    values (p_id, p_temporada, auth.uid(), 'Devolución a ' || v_nombre, p_importe_centimos, current_date, 'otros', p_usuario);
end;
$$;
revoke all on function privado.devolver(uuid, uuid, uuid, bigint) from public, anon, authenticated;

-- 6. Quien recibe la devolución la confirma o dice que no le ha llegado.
create or replace function privado.responder_devolucion(p_temporada uuid, p_id uuid, p_recibida boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_salida public.salidas_caja;
begin
    perform privado.exigir_miembro(p_temporada);
    select * into v_salida from public.salidas_caja where id = p_id and temporada_id = p_temporada for update;
    if not found or v_salida.beneficiario_id is null then raise exception 'La devolución ya no existe.'; end if;
    if v_salida.beneficiario_id <> auth.uid() then
        raise exception 'Solo quien la recibe puede confirmarla.' using errcode = '42501';
    end if;
    if p_recibida is null then raise exception 'Indica si has recibido el reembolso.'; end if;
    if v_salida.anulada_el is not null or v_salida.confirmada_el is not null then
        if p_recibida = (v_salida.confirmada_el is not null) then return; end if;
        raise exception 'La devolución ya tiene otra respuesta.';
    end if;
    if p_recibida then
        update public.salidas_caja set confirmada_el = now() where id = p_id;
    else
        update public.salidas_caja set anulada_el = now() where id = p_id;
    end if;
end;
$$;
revoke all on function privado.responder_devolucion(uuid, uuid, boolean) from public, anon, authenticated;

create or replace function public.devolver(p_temporada uuid, p_id uuid, p_usuario uuid, p_importe_centimos bigint)
returns void language sql security invoker set search_path = '' as $$
    select privado.devolver(p_temporada, p_id, p_usuario, p_importe_centimos)
$$;
create or replace function public.responder_devolucion(p_temporada uuid, p_id uuid, p_recibida boolean)
returns void language sql security invoker set search_path = '' as $$
    select privado.responder_devolucion(p_temporada, p_id, p_recibida)
$$;
revoke all on function public.devolver(uuid,uuid,uuid,bigint), public.responder_devolucion(uuid,uuid,boolean) from public, anon, authenticated;
grant execute on function privado.devolver(uuid,uuid,uuid,bigint), public.devolver(uuid,uuid,uuid,bigint),
    privado.responder_devolucion(uuid,uuid,boolean), public.responder_devolucion(uuid,uuid,boolean) to authenticated;
