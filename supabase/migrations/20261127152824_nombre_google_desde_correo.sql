begin;

create or replace function privado.crear_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    insert into public.perfiles(id, nombre_visible)
    values (new.id, coalesce(
        nullif(left(btrim(new.raw_user_meta_data->>'nombre_visible'), 100), ''),
        case when new.raw_app_meta_data->>'provider' = 'google' then
            nullif(left(btrim(split_part(new.email, '@', 1)), 100), '')
        end,
        'Miembro'
    ));
    return new;
end;
$$;

update public.perfiles p
set nombre_visible = left(btrim(split_part(u.email, '@', 1)), 100)
from auth.users u
where p.id = u.id and p.nombre_visible = 'Miembro'
    and u.raw_app_meta_data->>'provider' = 'google'
    and nullif(btrim(u.raw_user_meta_data->>'nombre_visible'), '') is null
    and btrim(split_part(u.email, '@', 1)) <> '';

commit;
