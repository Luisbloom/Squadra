-- Cuentas de prueba con el correo ya confirmado. Ejecutar en el SQL Editor sustituyendo
-- CLAVE_DE_PRUEBA por la contraseña elegida. Es idempotente: no duplica cuentas existentes.
-- El disparador squadra_crear_perfil crea el perfil con el nombre visible.
with cuentas(correo, nombre) as (values
    ('lucia@squadra.test', 'Lucía'),   -- responsable
    ('ana@squadra.test', 'Ana'),       -- capitana (editora)
    ('marcos@squadra.test', 'Marcos'), -- jugador (lector)
    ('nora@squadra.test', 'Nora'),     -- ajena a la temporada
    -- Solo para test/supabase, así sus temporadas no aparecen en la demo.
    ('prueba.responsable@squadra.test', 'Prueba Responsable'),
    ('prueba.capitana@squadra.test', 'Prueba Capitana'),
    ('prueba.jugador@squadra.test', 'Prueba Jugador')
), nuevas as (
    insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
        confirmation_token, recovery_token, email_change, email_change_token_new
    )
    select '00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated',
        c.correo, extensions.crypt('CLAVE_DE_PRUEBA', extensions.gen_salt('bf')), now(),
        '{"provider":"email","providers":["email"]}', jsonb_build_object('nombre_visible', c.nombre),
        now(), now(), '', '', '', ''
    from cuentas c
    where not exists (select 1 from auth.users u where u.email = c.correo)
    returning id, email
)
insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), n.id, n.id::text, 'email',
    jsonb_build_object('sub', n.id::text, 'email', n.email, 'email_verified', true), now(), now(), now()
from nuevas n;
