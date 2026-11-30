-- Jugadores de relleno para que la plantilla de la «Liga de invierno 2026-27» se vea
-- completa: un entrenador y diez jugadores. Requiere cuentas.sql y semilla.sql.
-- Sus cuentas tienen una contraseña aleatoria que nadie conoce: no sirven para entrar.
-- Es idempotente: no duplica cuentas ni miembros.
begin;

create temporary table relleno (correo text, nombre text, cargo text, posicion text, dorsal smallint)
on commit drop;
insert into relleno values
    ('javi@squadra.test',   'Javi',   'entrenador', null,      null),
    ('dani@squadra.test',   'Dani',   'jugador',    'cierre',  5),
    ('sergio@squadra.test', 'Sergio', 'jugador',    'ala',     7),
    ('pablo@squadra.test',  'Pablo',  'jugador',    'portero', 13),
    ('ivan@squadra.test',   'Iván',   'jugador',    'ala',     8),
    ('ruben@squadra.test',  'Rubén',  'jugador',    'cierre',  4),
    ('alex@squadra.test',   'Álex',   'jugador',    'pivot',   9),
    ('hugo@squadra.test',   'Hugo',   'jugador',    'ala',     14),
    ('mario@squadra.test',  'Mario',  'jugador',    'ala',     6),
    ('leo@squadra.test',    'Leo',    'jugador',    'cierre',  3),
    ('nico@squadra.test',   'Nico',   'jugador',    'portero', 12);

with nuevas as (
    insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
        confirmation_token, recovery_token, email_change, email_change_token_new
    )
    select '00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated',
        r.correo, extensions.crypt(gen_random_uuid()::text, extensions.gen_salt('bf')), now(),
        '{"provider":"email","providers":["email"]}', jsonb_build_object('nombre_visible', r.nombre),
        now(), now(), '', '', '', ''
    from relleno r
    where not exists (select 1 from auth.users u where u.email = r.correo)
    returning id, email
)
insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), n.id, n.id::text, 'email',
    jsonb_build_object('sub', n.id::text, 'email', n.email, 'email_verified', true), now(), now(), now()
from nuevas n;

insert into public.miembros (temporada_id, usuario_id, cargo, posicion, dorsal)
select 'd0000000-0000-4000-8000-000000000001'::uuid, u.id, r.cargo, r.posicion, r.dorsal
from relleno r join auth.users u on u.email = r.correo
on conflict do nothing;

-- Orden de incorporación de los integrantes a la temporada.
update public.miembros m set incorporado_el = case
        when u.email in ('lucia@squadra.test', 'ana@squadra.test', 'marcos@squadra.test')
            then '2026-09-01 18:00+02'::timestamptz
        when u.email in ('dani@squadra.test', 'sergio@squadra.test', 'javi@squadra.test')
            then '2026-09-02 18:00+02'::timestamptz
        else '2026-09-10 18:00+02'::timestamptz end
from auth.users u
where u.id = m.usuario_id and m.temporada_id = 'd0000000-0000-4000-8000-000000000001'
    and (u.email in (select correo from relleno)
         or u.email in ('lucia@squadra.test', 'ana@squadra.test', 'marcos@squadra.test'));

-- Primer partido con lista parcial. El segundo queda abierto, sin respuestas.
insert into public.asistencias (temporada_id, actividad_id, usuario_id, asiste, convocado, puesto)
select a.temporada_id, a.id, m.usuario_id, r.asiste, r.convocado, r.puesto
from (values
    ('ana@squadra.test', true, true, 'pivot'), ('marcos@squadra.test', true, true, null),
    ('dani@squadra.test', true, true, 'cierre'), ('ruben@squadra.test', false, false, null),
    ('pablo@squadra.test', true, true, 'portero'), ('sergio@squadra.test', true, false, null)
) r(correo,asiste,convocado,puesto)
join auth.users u on u.email=r.correo
join public.miembros m on m.usuario_id=u.id
join public.actividades a on a.temporada_id=m.temporada_id
where a.temporada_id='d0000000-0000-4000-8000-000000000001'
  and a.titulo='Partido contra AD Los Rosales' and a.fecha=date '2026-11-28'
on conflict (actividad_id,usuario_id) do nothing;

commit;
