-- Stripe es el único origen de nuevos cobros. Crear el cargo y abrir Checkout
-- no acreditan un ingreso. Solo el webhook del servidor confirma el pago.
drop function public.pagar_cuota(uuid, uuid, uuid, uuid, text, bigint);
drop function privado.pagar_cuota(uuid, uuid, uuid, uuid, text, bigint);
drop function public.resolver_pago(uuid, uuid, text);
drop function privado.resolver_pago(uuid, uuid, text);

-- La caja queda disponible para consulta. Sus movimientos y devoluciones
-- históricos se conservan en el estado anterior al cambio.
drop function public.pagar_con_caja(uuid, uuid, text, bigint, date, text);
drop function privado.pagar_con_caja(uuid, uuid, text, bigint, date, text);
drop function public.anular_salida(uuid, uuid);
drop function privado.anular_salida(uuid, uuid);
drop function public.devolver(uuid, uuid, uuid, bigint);
drop function privado.devolver(uuid, uuid, uuid, bigint);
drop function public.responder_devolucion(uuid, uuid, boolean);
drop function privado.responder_devolucion(uuid, uuid, boolean);

-- El servidor usa las RPC de Stripe (SECURITY DEFINER en privado).
-- Ningún rol de la API necesita modificar directamente el libro de caja.
revoke insert, update, delete, truncate on public.pagos, public.salidas_caja
    from public, anon, authenticated, service_role;

-- No se cancela un pago manual pendiente al migrar. El índice
-- un_pago_activo_por_cargo y la reserva de Checkout ya lo tienen en cuenta:
-- volver a cobrar requeriría comprobar primero qué ocurrió con ese dinero.
-- Proteger también el historial rechazado o caducado del borrado en cascada.
create or replace function privado.eliminar_cuota(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if exists (select 1 from public.pagos where temporada_id = p_temporada and cuota_id = p_id) then
        raise exception 'Esta cuota ya tiene pagos; no se puede borrar.';
    end if;
    delete from public.cuotas where temporada_id = p_temporada and id = p_id;
end;
$$;
