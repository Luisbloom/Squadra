-- Ejecutar tras cuentas, semilla, relleno y cuotas. Solo lee la demo inicial.
begin;
do $$
declare
    liga constant uuid := 'd0000000-0000-4000-8000-000000000001';
    verano constant uuid := 'd0000000-0000-4000-8000-000000000003';
    marcos uuid := (select id from auth.users where email='marcos@squadra.test');
    nora uuid := (select id from auth.users where email='nora@squadra.test');
begin
    if marcos is null or nora is null then raise exception 'Faltan cuentas de demo'; end if;
    if (select count(*) from public.miembros where temporada_id=liga) <> 14
       or (select count(distinct cargo) from public.miembros where temporada_id=liga) <> 4 then
        raise exception 'Plantilla o cargos incompletos';
    end if;
    if (select count(*) from public.actividades where temporada_id=liga) <> 6
       or (select count(distinct categoria) from public.actividades where temporada_id=liga) <> 4
       or (select count(*) from public.asistencias where temporada_id=liga and convocado) <> 4
       or not exists(select 1 from public.asistencias where temporada_id=liga and not asiste)
       or exists(select 1 from public.asistencias where temporada_id=liga and convocado and asiste is not true) then
        raise exception 'Agenda, respuestas o convocatoria incompletas';
    end if;
    if not exists(select 1 from public.temporadas where id=verano and archivada_el is not null)
       or not exists(select 1 from public.actividades where temporada_id=verano) then
        raise exception 'Falta el historial de verano';
    end if;
    if (select count(*) from public.cargos_cuota where temporada_id=liga) <> 15
       or (select sum(importe_centimos) from public.cargos_cuota where temporada_id=liga) <> 23950
       or exists(select 1 from public.pagos where temporada_id=liga)
       or exists(select 1 from public.salidas_caja where temporada_id=liga) then
        raise exception 'La caja inicial o las cuotas no cuadran';
    end if;
    perform set_config('request.jwt.claim.sub',marcos::text,true);
    set local role authenticated;
    if (select count(*) from public.cargos_cuota where temporada_id=liga) <> 3
       or (select sum(importe_centimos) from public.cargos_cuota where temporada_id=liga) <> 5700
       or exists(select 1 from public.temporadas where id=verano) then
        raise exception 'Los permisos o los importes de Marcos son incorrectos';
    end if;
    perform set_config('request.jwt.claim.sub',nora::text,true);
    if exists(select 1 from public.temporadas where id=liga)
       or exists(select 1 from public.cargos_cuota where temporada_id=liga)
       or exists(select 1 from public.asistencias where temporada_id=liga) then
        raise exception 'La cuenta ajena ve datos de la liga';
    end if;
end $$;
rollback;
