-- Los pagos entre miembros se harán dentro de la app y los apuntará el servidor
-- al confirmarse el cobro. Nadie los marca a mano: un jugador podría dejar su
-- deuda a cero sin pagar.
drop function if exists public.registrar_transferencia(uuid, uuid, uuid, uuid, bigint);
drop function if exists public.deshacer_transferencia(uuid, uuid);
drop function if exists privado.registrar_transferencia(uuid, uuid, uuid, uuid, bigint);
drop function if exists privado.deshacer_transferencia(uuid, uuid);
drop function if exists privado.exigir_parte(uuid, uuid, uuid);
