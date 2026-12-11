-- Datos de demostración. Requiere haber ejecutado supabase/demo/cuentas.sql.
-- Se puede repetir: borra y vuelve a crear las temporadas de la demo.
begin;

create temporary table demo_cuentas on commit drop as
select
    (select id from auth.users where email = 'lucia@squadra.test') as lucia,
    (select id from auth.users where email = 'ana@squadra.test') as ana,
    (select id from auth.users where email = 'marcos@squadra.test') as marcos,
    (select id from auth.users where email = 'nora@squadra.test') as nora;

-- Limpieza de una ejecución anterior.
create temporary table demo_viejas on commit drop as
select id from public.temporadas
where id in ('d0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002',
             'd0000000-0000-4000-8000-000000000003');
do $$
begin
    if exists (select 1 from public.pagos where temporada_id in (select id from demo_viejas)
               and metodo='tarjeta' and estado='pendiente') then
        raise exception 'Hay pagos pendientes en la demo. Comprueba su estado en Stripe antes de reiniciar.';
    end if;
    if exists (select 1 from storage.objects where bucket_id='documentos-temporada'
               and split_part(name,'/',1) in (select id::text from demo_viejas)) then
        raise exception 'Retira primero los documentos de estas temporadas desde la app o Storage.';
    end if;
end $$;
delete from public.fichas_documentos where temporada_id in (select id from demo_viejas);
delete from public.pagos where temporada_id in (select id from demo_viejas);
delete from public.cuotas where temporada_id in (select id from demo_viejas);
delete from public.salidas_caja where temporada_id in (select id from demo_viejas);
delete from public.repartos where temporada_id in (select id from demo_viejas);
delete from public.gastos where temporada_id in (select id from demo_viejas);
delete from public.actividades where temporada_id in (select id from demo_viejas);
delete from public.invitaciones where temporada_id in (select id from demo_viejas);
delete from public.miembros where temporada_id in (select id from demo_viejas);
delete from public.temporadas where id in (select id from demo_viejas);

-- Temporada compartida: Lucía responsable, Ana capitana, Marcos jugador.
insert into public.temporadas (id, nombre, nombre_equipo, sede, fecha_inicio, fecha_fin, descripcion)
values ('d0000000-0000-4000-8000-000000000001', 'Liga de invierno 2026-27', 'Squadra FS',
        'Pabellón Municipal Norte', '2026-09-01', '2027-06-30',
        'Liga municipal de fútbol sala, categoría senior.');
insert into public.miembros (temporada_id, usuario_id, cargo, posicion, dorsal)
select 'd0000000-0000-4000-8000-000000000001'::uuid, lucia, 'responsable', 'portero', 1::smallint from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000001', ana, 'capitan', 'pivot', 10 from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000001', marcos, 'jugador', 'ala', 11 from demo_cuentas;

insert into public.actividades (id, temporada_id, autor_id, titulo, fecha, hora_inicio, hora_fin,
    categoria, pabellon, direccion, hora_convocatoria, notas, notas_equipamiento)
select gen_random_uuid(), 'd0000000-0000-4000-8000-000000000001', autor, titulo, fecha::date,
    inicio::time, fin::time, categoria, pabellon, direccion, convocatoria::time, notas, equipamiento
-- Fechas relativas a hoy: la demo siempre tiene un partido jugado y otro por jugar.
from demo_cuentas, lateral (values
    (ana, 'Entrenamiento', current_date - 6, '20:30', '22:00', 'entrenamiento', 'Pabellón Municipal Norte',
        'Calle del Deporte 4', '20:00', null, 'Peto blanco y balón propio'),
    (lucia, 'Reunión: convocatoria del sábado', current_date - 4, '21:15', '21:45', 'reunion', null,
        'Bar La Esquina', null, 'Repasamos quién va en cada coche.', null),
    (ana, 'Salida en coches a Getafe', current_date - 2, '09:30', null, 'desplazamiento', null,
        'Puerta del Pabellón Municipal Norte', null, null, null),
    (lucia, 'Partido contra AD Los Rosales', current_date - 2, '11:00', '12:30', 'partido',
        'Polideportivo Getafe Sur', 'Avenida de las Ciudades 12, Getafe', '10:15', null, 'Equipación roja'),
    (ana, 'Entrenamiento', current_date + 1, '20:30', '22:00', 'entrenamiento', 'Pabellón Municipal Norte',
        'Calle del Deporte 4', '20:00', 'Trabajo de presión y salida de balón.', null),
    (lucia, 'Jornada 8 · CD Las Acacias', current_date + 3, '18:00', '19:30', 'partido',
        'Pabellón Municipal Norte', 'Calle del Deporte 4', '17:15', 'Partido en casa.', 'Equipación blanca')
) as a(autor, titulo, fecha, inicio, fin, categoria, pabellon, direccion, convocatoria, notas, equipamiento);

-- Torneo de Ana, con Lucía de capitana; Marcos no está, así que no lo ve.
insert into public.temporadas (id, nombre, nombre_equipo, sede, fecha_inicio, fecha_fin)
values ('d0000000-0000-4000-8000-000000000002', 'Torneo de Navidad', 'Squadra FS',
        'Polideportivo Sur', current_date + 8, current_date + 10);
insert into public.miembros (temporada_id, usuario_id, cargo)
select 'd0000000-0000-4000-8000-000000000002'::uuid, ana, 'responsable' from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000002', lucia, 'capitan' from demo_cuentas;

-- Temporada pasada de Lucía y Ana, ya archivada: solo lectura.
insert into public.temporadas (id, nombre, nombre_equipo, sede, fecha_inicio, fecha_fin, descripcion)
values ('d0000000-0000-4000-8000-000000000003', 'Liga de verano 2026', 'Squadra FS',
        'Pabellón Municipal Norte', '2026-06-01', '2026-08-31', 'Liga de verano, ya terminada.');
insert into public.miembros (temporada_id, usuario_id, cargo)
select 'd0000000-0000-4000-8000-000000000003'::uuid, lucia, 'responsable' from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000003', ana, 'capitan' from demo_cuentas;
insert into public.actividades (id, temporada_id, autor_id, titulo, fecha, hora_inicio, categoria, pabellon)
select gen_random_uuid(), 'd0000000-0000-4000-8000-000000000003', ana,
       'Final de la liga de verano', '2026-08-29', '19:00', 'partido', 'Pabellón Municipal Norte'
from demo_cuentas;
update public.temporadas set archivada_el = '2026-09-01 10:00+02'
where id = 'd0000000-0000-4000-8000-000000000003';

commit;
