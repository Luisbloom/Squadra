-- Un único retrato por usuario. Los permisos de lectura siguen la RLS de perfiles.
alter table public.perfiles add column foto_revision text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos-perfil', 'fotos-perfil', false, 98304, array['image/jpeg']);

create policy leer_foto_perfil on storage.objects for select to authenticated
using (bucket_id = 'fotos-perfil' and exists (
    select 1 from public.perfiles p where storage.objects.name = p.id::text || '.jpg'
));

create policy subir_foto_propia on storage.objects for insert to authenticated
with check (bucket_id = 'fotos-perfil' and name = (select auth.uid())::text || '.jpg');

create policy cambiar_foto_propia on storage.objects for update to authenticated
using (bucket_id = 'fotos-perfil' and name = (select auth.uid())::text || '.jpg')
with check (bucket_id = 'fotos-perfil' and name = (select auth.uid())::text || '.jpg');

create policy quitar_foto_propia on storage.objects for delete to authenticated
using (bucket_id = 'fotos-perfil' and name = (select auth.uid())::text || '.jpg');

-- Storage mueve los bytes. Su transacción de metadatos publica o retira la
-- revisión junto con el objeto para que la aplicación sepa cuándo descargarlo.
create function privado.sincronizar_foto_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
    if tg_op = 'DELETE' then
        update public.perfiles set foto_revision = null
        where id = split_part(old.name, '.', 1)::uuid;
    else
        update public.perfiles set foto_revision = gen_random_uuid()::text
        where id = split_part(new.name, '.', 1)::uuid;
    end if;
    return null;
end;
$$;
revoke all on function privado.sincronizar_foto_perfil() from public, anon, authenticated;
create trigger actualizar_foto_perfil after insert or update of version on storage.objects
    for each row when (new.bucket_id = 'fotos-perfil')
    execute function privado.sincronizar_foto_perfil();
create trigger retirar_foto_perfil after delete on storage.objects
    for each row when (old.bucket_id = 'fotos-perfil')
    execute function privado.sincronizar_foto_perfil();
