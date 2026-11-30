begin;

create or replace function privado.crear_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    insert into public.perfiles(id, nombre_visible)
    values (new.id, coalesce(
        case when new.raw_app_meta_data->>'provider' = 'google' then
            left(coalesce(nullif(btrim(new.raw_user_meta_data->>'full_name'), ''),
                          nullif(btrim(new.raw_user_meta_data->>'name'), '')), 100)
        end,
        nullif(left(btrim(new.raw_user_meta_data->>'nombre_visible'), 100), ''),
        'Miembro'
    ));
    return new;
end;
$$;

with nombres as (
    select u.id, u.email, left(coalesce(nullif(btrim(i.identity_data->>'full_name'), ''),
                                         nullif(btrim(i.identity_data->>'name'), '')), 100) as nombre
    from auth.users u join auth.identities i on i.user_id = u.id and i.provider = 'google'
    where u.raw_app_meta_data->>'provider' = 'google'
      and nullif(btrim(u.raw_user_meta_data->>'nombre_visible'), '') is null
)
update public.perfiles p set nombre_visible = n.nombre
from nombres n where p.id = n.id and n.nombre is not null
    and p.nombre_visible in ('Miembro', left(split_part(n.email, '@', 1), 100));

commit;
