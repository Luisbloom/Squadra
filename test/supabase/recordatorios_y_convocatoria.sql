-- Ejecutar en el SQL Editor de un entorno de pruebas. Todo se revierte.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    partido uuid := gen_random_uuid();
    v_cuota uuid := gen_random_uuid();
    usuarios uuid[] := '{}';
    jugador uuid;
    reserva uuid;
    siguiente uuid;
begin
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Verificación','Equipo','Pista',current_date,current_date);
    for i in 1..15 loop
        jugador := gen_random_uuid();
        insert into auth.users(id,email,raw_user_meta_data)
            values(jugador,jugador::text || '@example.test','{"nombre_visible":"Prueba"}');
        insert into public.miembros(temporada_id,usuario_id,cargo)
            values(temporada,jugador,case when i=1 then 'responsable' else 'jugador' end);
        usuarios := array_append(usuarios,jugador);
    end loop;
    perform set_config('request.jwt.claim.sub',usuarios[1]::text,true);
    insert into public.actividades(id,temporada_id,autor_id,titulo,fecha,hora_inicio,categoria)
        values(partido,temporada,usuarios[1],'Final',current_date,'18:00','partido');
    for i in 1..14 loop
        perform public.cambiar_participacion(temporada,partido,true,usuarios[i]);
    end loop;
    begin
        perform public.cambiar_participacion(temporada,partido,true,usuarios[15]);
        raise exception 'Se admitió un jugador número 15';
    exception when raise_exception then
        if sqlerrm <> 'Ya hay 14 convocados.' then raise; end if;
    end;
    perform public.cambiar_participacion(temporada,partido,false,usuarios[2]);
    perform public.cambiar_participacion(temporada,partido,true,usuarios[15]);
    if (select count(*) from public.asistencias where actividad_id=partido and convocado) <> 14 then
        raise exception 'Recuento de convocatoria incorrecto';
    end if;

    insert into public.cuotas(id,temporada_id,autor_id,concepto,fecha_limite)
        values(v_cuota,temporada,usuarios[1],'Prueba de reintento',date '2000-01-01');
    insert into public.cargos_cuota(temporada_id,cuota_id,usuario_id,importe_centimos)
        select temporada,v_cuota,u,2000 from unnest(usuarios[1:3]) u;

    -- El flujo anterior marcaba el cargo aun cuando fallaba el proveedor.
    perform * from privado.recordatorios_vencidos();
    if exists(select 1 from privado.recordatorios_vencidos() where asunto='Cuota vencida: Prueba de reintento') then
        raise exception 'El flujo anterior no reprodujo la pérdida de reintento';
    end if;
    if (select count(*) from public.cargos_cuota where cuota_id=v_cuota and recordado_el is not null) <> 3 then
        raise exception 'No se reservaron los tres cargos de prueba';
    end if;
    update public.cargos_cuota set recordado_el=null where cuota_id=v_cuota;
    select r.reserva into strict reserva from public.reservar_recordatorios() r
        where r.cuota=v_cuota and r.usuario=usuarios[1];
    if exists(select 1 from public.reservar_recordatorios() r where r.cuota=v_cuota) then
        raise exception 'Se duplicó la reserva activa';
    end if;
    select reserva_aviso into siguiente from public.cargos_cuota where cuota_id=v_cuota and usuario_id=usuarios[2];
    perform public.finalizar_recordatorio(v_cuota,usuarios[2],siguiente,'aceptado');
    perform public.finalizar_recordatorio(v_cuota,usuarios[1],reserva,'rechazado');
    update public.cargos_cuota set reservado_el=now()-interval '15 minutes' where cuota_id=v_cuota and usuario_id=usuarios[1];
    select r.reserva into strict siguiente from public.reservar_recordatorios() r
        where r.cuota=v_cuota and r.usuario=usuarios[1];
    perform public.finalizar_recordatorio(v_cuota,usuarios[1],reserva,'aceptado');
    if exists(select 1 from public.cargos_cuota where cuota_id=v_cuota and usuario_id=usuarios[1] and recordado_el is not null) then
        raise exception 'Se confirmó una reserva antigua';
    end if;
    perform public.finalizar_recordatorio(v_cuota,usuarios[1],siguiente,'aceptado');
    if not exists(select 1 from public.cargos_cuota where cuota_id=v_cuota and usuario_id=usuarios[1] and recordado_el is not null) then
        raise exception 'El reintento aceptado debe confirmar el recordatorio';
    end if;
    update public.cargos_cuota set reservado_el=now()-interval '15 minutes' where cuota_id=v_cuota and usuario_id=usuarios[3];
    insert into public.pagos(id,temporada_id,de_id,cuota_id,importe_centimos,metodo,estado,registrado_por,resuelto_el,resuelto_por)
        values(gen_random_uuid(),temporada,usuarios[3],v_cuota,2000,'efectivo','confirmado',usuarios[1],now(),usuarios[1]);
    if exists(select 1 from public.reservar_recordatorios() r where r.cuota=v_cuota) then
        raise exception 'Envío a un cargo pagado o ya recordado';
    end if;
end $$;
rollback;
