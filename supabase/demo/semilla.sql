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
from demo_cuentas, lateral (values
    (ana, 'Entrenamiento', '2026-11-24', '20:30', '22:00', 'entrenamiento', 'Pabellón Municipal Norte',
        'Calle del Deporte 4', '20:00', null, 'Peto blanco y balón propio'),
    (lucia, 'Reunión: convocatoria del sábado', '2026-11-26', '21:15', '21:45', 'reunion', null,
        'Bar La Esquina', null, 'Repasamos quién va en cada coche.', null),
    (ana, 'Salida en coches a Getafe', '2026-11-28', '09:30', null, 'desplazamiento', null,
        'Puerta del Pabellón Municipal Norte', null, null, null),
    (lucia, 'Partido contra AD Los Rosales', '2026-11-28', '11:00', '12:30', 'partido',
        'Polideportivo Getafe Sur', 'Avenida de las Ciudades 12, Getafe', '10:15', null, 'Equipación roja'),
    (ana, 'Entrenamiento', '2026-12-01', '20:30', '22:00', 'entrenamiento', 'Pabellón Municipal Norte',
        'Calle del Deporte 4', '20:00', null, null)
) as a(autor, titulo, fecha, inicio, fin, categoria, pabellon, direccion, convocatoria, notas, equipamiento);

-- Gastos del ejemplo del enunciado: total 150 €, saldos Ana +80, Marcos −25, Lucía −55.
insert into public.gastos (id, temporada_id, autor_id, pagador_id, concepto, importe_centimos, fecha, categoria, modalidad)
select 'd0000000-0000-4000-8000-0000000000a1'::uuid, 'd0000000-0000-4000-8000-000000000001'::uuid, ana, ana,
    'Alquiler de pista de noviembre', 12000, '2026-11-02'::date, 'alquiler_pista', 'iguales' from demo_cuentas
union all
select 'd0000000-0000-4000-8000-0000000000a2', 'd0000000-0000-4000-8000-000000000001', lucia, marcos,
    'Gasolina a Getafe', 3000, '2026-11-28', 'transporte', 'iguales' from demo_cuentas;
insert into public.repartos (temporada_id, gasto_id, usuario_id, orden, importe_centimos)
select 'd0000000-0000-4000-8000-000000000001'::uuid, 'd0000000-0000-4000-8000-0000000000a1'::uuid, ana, 1, 4000 from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-0000000000a1', marcos, 2, 4000 from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-0000000000a1', lucia, 3, 4000 from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-0000000000a2', marcos, 1, 1500 from demo_cuentas
union all select 'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-0000000000a2', lucia, 2, 1500 from demo_cuentas;

-- Torneo de Ana, con Lucía de capitana; Marcos no está, así que no lo ve.
insert into public.temporadas (id, nombre, nombre_equipo, sede, fecha_inicio, fecha_fin)
values ('d0000000-0000-4000-8000-000000000002', 'Torneo de Navidad', 'Squadra FS',
        'Polideportivo Sur', '2026-12-19', '2026-12-21');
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
update public.temporadas set archivada_el = '2026-09-01 10:00+02'
where id = 'd0000000-0000-4000-8000-000000000003';

commit;
