-- Escaneo de seguridad del 10/12: una sola cuenta podía disparar 200 correos
-- al día a direcciones cualquiera (5 temporadas × 40 invitaciones) y las
-- cuotas no tenían límite. Con el plan gratuito de Resend (100 al día para
-- toda la plataforma) eso agotaba el cupo: nadie recibía ese día la
-- confirmación de su cuenta, la recuperación de su contraseña ni sus recibos,
-- y Squadra servía para mandar spam con su dominio.
-- Ahora los avisos que pide la app (invitaciones y cuotas) tienen un tope por
-- cuenta y otro para toda la plataforma, que deja margen para los correos de
-- Auth, los recibos y los recordatorios. Pasado el tope, la invitación o la
-- cuota se crean igual y la app ofrece compartir el código.
begin;

create table privado.correos_avisos (
    dia date not null default current_date,
    actor uuid not null,
    enviados integer not null default 0,
    primary key (dia, actor)
);
alter table privado.correos_avisos enable row level security;

create function privado.reservar_correos_avisos(p_actor uuid, p_cantidad integer) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
    if p_cantidad <= 0 then return true; end if;
    perform pg_advisory_xact_lock(hashtextextended('reservar_correos_avisos', 0));
    if coalesce((select enviados from privado.correos_avisos
                 where dia = current_date and actor = p_actor), 0) + p_cantidad > 30
       or coalesce((select sum(enviados) from privado.correos_avisos
                    where dia = current_date), 0) + p_cantidad > 60 then
        return false;
    end if;
    insert into privado.correos_avisos(dia, actor, enviados) values (current_date, p_actor, p_cantidad)
    on conflict (dia, actor) do update set enviados = privado.correos_avisos.enviados + excluded.enviados;
    delete from privado.correos_avisos where dia < current_date - 7;
    return true;
end;
$$;
create function public.reservar_correos_avisos(p_actor uuid, p_cantidad integer) returns boolean
language sql volatile security invoker set search_path = ''
as $$ select privado.reservar_correos_avisos(p_actor, p_cantidad) $$;
revoke all on function privado.reservar_correos_avisos(uuid, integer),
    public.reservar_correos_avisos(uuid, integer) from public, anon, authenticated;
grant execute on function privado.reservar_correos_avisos(uuid, integer),
    public.reservar_correos_avisos(uuid, integer) to service_role;

commit;
