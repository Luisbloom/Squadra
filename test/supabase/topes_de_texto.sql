-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Los textos libres tienen tope aunque se llame a la API sin pasar por la app,
-- y las funciones de avisos push siguen funcionando desde su envoltorio.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    yo uuid := gen_random_uuid();
begin
    insert into auth.users(id,email,raw_user_meta_data) values
        (yo,yo::text || '@example.test','{"nombre_visible":"Responsable"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values(temporada,'Liga','Equipo','Pista',current_date,current_date+30);
    insert into public.miembros(temporada_id,usuario_id,cargo) values(temporada,yo,'responsable');
    perform set_config('request.jwt.claim.sub',yo::text,true);
    perform set_config('request.jwt.claim.role','authenticated',true);

    begin
        perform public.editar_temporada(temporada,repeat('A',121),'Equipo','Pista',current_date,current_date+30,'');
        raise exception 'Aceptó un nombre de temporada de 121 caracteres';
    exception when check_violation then null;
    end;
    perform public.editar_temporada(temporada,repeat('A',120),'Equipo','Pista',current_date,current_date+30,repeat('d',1000));

    begin
        perform public.crear_cuota(temporada,gen_random_uuid(),repeat('C',1000000),array[yo],array[100],null);
        raise exception 'Aceptó un concepto de cuota de 1 MB';
    exception when check_violation then null;
    end;

    begin
        perform public.guardar_actividad(temporada,gen_random_uuid(),false,'Entreno',current_date+1,'10:00','11:00',
            'entrenamiento','Pista','Calle',null,repeat('n',1001),'');
        raise exception 'Aceptó unas notas de 1001 caracteres';
    exception when check_violation then null;
    end;

    perform public.activar_push_android(repeat('t',30));
    if not public.push_activo('fcm:' || repeat('t',30)) then
        raise exception 'El envoltorio de avisos no registró el dispositivo';
    end if;
    perform public.desactivar_push('fcm:' || repeat('t',30));
    if public.push_activo('fcm:' || repeat('t',30)) then
        raise exception 'El envoltorio de avisos no quitó el dispositivo';
    end if;
    if exists(select from pg_proc where pronamespace='public'::regnamespace and prosecdef
              and proname in ('activar_push','activar_push_android','clave_push','desactivar_push','push_activo')) then
        raise exception 'Queda una función de avisos SECURITY DEFINER en public';
    end if;
end $$;
rollback;
