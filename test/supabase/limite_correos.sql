-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Los avisos por correo que pide la app tienen tope por cuenta (30 al día) y
-- para toda la plataforma (60), y solo el servidor puede reservarlos.
begin;
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
begin
    delete from privado.correos_avisos;
    if not public.reservar_correos_avisos(a, 25) then raise exception 'Rechazó un envío normal'; end if;
    if public.reservar_correos_avisos(a, 6) then raise exception 'Una cuenta superó 30 correos al día'; end if;
    if not public.reservar_correos_avisos(a, 5) then raise exception 'No dejó llegar justo a 30'; end if;
    if not public.reservar_correos_avisos(b, 30) then raise exception 'Rechazó a otra cuenta dentro de su tope'; end if;
    if public.reservar_correos_avisos(c, 1) then raise exception 'La plataforma superó 60 correos al día'; end if;
    if not public.reservar_correos_avisos(c, 0) then raise exception 'Un aviso sin destinatarios no debe gastar cupo'; end if;
    if has_function_privilege('authenticated', 'public.reservar_correos_avisos(uuid,integer)', 'execute') then
        raise exception 'Un usuario puede tocar el cupo de correos';
    end if;
end $$;
rollback;
