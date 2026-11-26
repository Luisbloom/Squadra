-- El rol de las Edge Functions tiene EXECUTE, pero no escribe las tablas
-- del proyecto directamente. Solo esta operación confirma una reserva vigente.
alter function public.finalizar_recordatorio(uuid,uuid,uuid,text) set schema privado;
alter function privado.finalizar_recordatorio(uuid,uuid,uuid,text) security definer;
create function public.finalizar_recordatorio(p_cuota uuid,p_usuario uuid,p_reserva uuid,p_estado text)
returns void language sql security invoker set search_path = '' as $$
    select privado.finalizar_recordatorio(p_cuota,p_usuario,p_reserva,p_estado)
$$;
revoke all on function public.finalizar_recordatorio(uuid,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.finalizar_recordatorio(uuid,uuid,uuid,text) to service_role;
revoke execute on function public.recordatorios_vencidos(), privado.recordatorios_vencidos() from service_role;
