-- Ejecución en el SQL Editor con las migraciones de Squadra. Todo se revierte.
-- Códigos de invitación cortos: se aceptan escritos de cualquier forma
-- (minúsculas, guion, espacios), las antiguas en UUID siguen valiendo y el
-- código sigue sin servir a otra cuenta.
begin;
do $$
declare
    temporada uuid := gen_random_uuid();
    dueno uuid := gen_random_uuid();
    invitada uuid := gen_random_uuid();
    vieja uuid := gen_random_uuid();
    intrusa uuid := gen_random_uuid();
    codigo_viejo text := gen_random_uuid()::text;
begin
    insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
        (dueno,'dueno@example.test',now(),'{"nombre_visible":"Dueño"}'),
        (invitada,'invitada@example.test',now(),'{"nombre_visible":"Invitada"}'),
        (vieja,'vieja@example.test',now(),'{"nombre_visible":"Vieja"}'),
        (intrusa,'intrusa@example.test',now(),'{"nombre_visible":"Intrusa"}');
    insert into public.temporadas(id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin)
        values (temporada,'Liga','Equipo','Pista',current_date,current_date+60);
    insert into public.miembros(temporada_id,usuario_id,cargo) values (temporada,dueno,'responsable');
    perform set_config('request.jwt.claim.role','authenticated',true);

    perform set_config('request.jwt.claim.sub',dueno::text,true);
    perform public.crear_invitacion(temporada,'invitada@example.test','jugador','K7QM2XPA');
    perform public.crear_invitacion(temporada,'vieja@example.test','capitan',codigo_viejo);
    begin
        perform public.crear_invitacion(temporada,'otra@example.test','jugador','ABC');
        raise exception 'Aceptó un código demasiado corto';
    exception when raise_exception then
        if sqlerrm <> 'Código de invitación no válido.' then raise; end if;
    end;
    -- El correo del aviso reconoce el código tal como lo envía la app.
    if not exists (select from public.correos_aviso(dueno,'invitacion',
            (select id from public.invitaciones where correo='invitada@example.test'),'K7QM2XPA') c
            where c.texto like '%K7QM-2XPA%') then
        raise exception 'El aviso por correo no enseña el código corto con guion';
    end if;

    -- Otra cuenta con el código bueno no entra.
    perform set_config('request.jwt.claim.sub',intrusa::text,true);
    begin
        perform public.aceptar_invitacion('K7QM-2XPA');
        raise exception 'El código sirvió a otra cuenta';
    exception when insufficient_privilege then null;
    end;

    -- La invitada entra escribiéndolo como sea.
    perform set_config('request.jwt.claim.sub',invitada::text,true);
    if public.aceptar_invitacion('  k7qm-2xpa ') <> temporada then raise exception 'No aceptó el código corto'; end if;

    -- Las invitaciones antiguas siguen valiendo, también en mayúsculas.
    perform set_config('request.jwt.claim.sub',vieja::text,true);
    if public.aceptar_invitacion(upper(codigo_viejo)) <> temporada then raise exception 'No aceptó el UUID antiguo'; end if;

    if (select count(*) from public.miembros where temporada_id=temporada) <> 3 then
        raise exception 'La plantilla no quedó con las dos invitadas';
    end if;
end $$;
rollback;
