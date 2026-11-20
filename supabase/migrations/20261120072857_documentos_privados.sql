begin;

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('documentos-temporada', 'documentos-temporada', false, 10485760,
    array['application/pdf','image/jpeg','image/png'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.fichas_documentos (
    id uuid primary key,
    temporada_id uuid not null,
    autor_id uuid not null,
    titulo text not null check (btrim(titulo) <> ''),
    categoria text not null check (categoria in ('reserva_pista','reglamento','recibo','foto_equipamiento','otro')),
    ruta text unique not null,
    tipo_mime text not null check (tipo_mime in ('application/pdf','image/jpeg','image/png')),
    tamano_bytes bigint not null check (tamano_bytes between 1 and 10485760),
    estado text not null default 'pendiente' check (estado in ('pendiente','disponible','retirando')),
    subido_el timestamptz,
    check (estado <> 'disponible' or subido_el is not null),
    foreign key (temporada_id, autor_id) references public.miembros (temporada_id, usuario_id)
);
create index if not exists documentos_por_autor on public.fichas_documentos (temporada_id, autor_id);
alter table public.fichas_documentos enable row level security;
drop policy if exists leer_fichas on public.fichas_documentos;
create policy leer_fichas on public.fichas_documentos for select to authenticated using (
    privado.mi_rol(temporada_id) is not null and
    (estado = 'disponible' or autor_id = (select auth.uid()) or privado.mi_rol(temporada_id) = 'propietario')
);

-- El listado normal solo incluye subidas confirmadas. El autor y el responsable
-- pueden recuperar trabajos interrumpidos consultando las fichas en proceso.
create or replace view public.documentos with (security_invoker = true) as
select id, temporada_id, autor_id, titulo, categoria, ruta, tipo_mime, tamano_bytes, subido_el
from public.fichas_documentos where estado = 'disponible';
revoke all on public.fichas_documentos, public.documentos from public, anon, authenticated;
grant select on public.fichas_documentos, public.documentos to authenticated;

create or replace function privado.preparar_documento(
    p_temporada uuid, p_id uuid, p_titulo text, p_categoria text, p_tipo_mime text, p_tamano_bytes bigint
) returns text language plpgsql security definer set search_path = '' as $$
declare
    v_ficha public.fichas_documentos%rowtype;
    v_ruta text;
begin
    perform privado.exigir_escritura(p_temporada);
    select * into v_ficha from public.fichas_documentos where temporada_id = p_temporada and id = p_id;
    if found then
        if v_ficha.autor_id <> auth.uid() or v_ficha.estado = 'retirando'
            or (v_ficha.tipo_mime, v_ficha.tamano_bytes) is distinct from (p_tipo_mime, p_tamano_bytes) then
            raise exception 'Esta reserva ya corresponde a otro archivo.';
        end if;
        return v_ficha.ruta;
    end if;
    v_ruta := p_temporada::text || '/' || p_id::text ||
        case p_tipo_mime when 'application/pdf' then '.pdf' when 'image/jpeg' then '.jpg' when 'image/png' then '.png' end;
    insert into public.fichas_documentos(id, temporada_id, autor_id, titulo, categoria, ruta, tipo_mime, tamano_bytes)
    values (p_id, p_temporada, auth.uid(), p_titulo, p_categoria, v_ruta, p_tipo_mime, p_tamano_bytes);
    return v_ruta;
end;
$$;

create or replace function privado.ficha_para_editar(p_temporada uuid, p_id uuid)
returns public.fichas_documentos language plpgsql security definer set search_path = '' as $$
declare
    v_ficha public.fichas_documentos%rowtype;
begin
    perform privado.exigir_escritura(p_temporada);
    select * into v_ficha from public.fichas_documentos where temporada_id = p_temporada and id = p_id;
    if not found then raise exception 'No se encuentra el documento.'; end if;
    perform privado.exigir_escritura(p_temporada, false, v_ficha.autor_id);
    return v_ficha;
end;
$$;
revoke all on function privado.ficha_para_editar(uuid, uuid) from public, anon, authenticated;

-- Subir por la API de Storage con upsert=false. Si se perdió la respuesta de
-- la subida, confirmar el mismo id permite recuperar el resultado sin duplicar.
create or replace function privado.confirmar_documento(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_ficha public.fichas_documentos%rowtype;
    v_objeto storage.objects%rowtype;
begin
    v_ficha := privado.ficha_para_editar(p_temporada, p_id);
    if v_ficha.estado = 'disponible' then return; end if;
    if v_ficha.estado <> 'pendiente' then raise exception 'El documento está en proceso de retirada.'; end if;
    select * into v_objeto from storage.objects where bucket_id = 'documentos-temporada' and name = v_ficha.ruta;
    if not found then raise exception 'Falta subir el archivo.'; end if;
    if v_objeto.metadata->>'mimetype' is distinct from v_ficha.tipo_mime
        or (v_objeto.metadata->>'size')::bigint is distinct from v_ficha.tamano_bytes then
        raise exception 'El formato o el tamaño del archivo no coinciden con la reserva.';
    end if;
    update public.fichas_documentos set estado = 'disponible', subido_el = v_objeto.created_at where id = p_id;
end;
$$;

create or replace function privado.editar_documento(p_temporada uuid, p_id uuid, p_titulo text, p_categoria text)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.ficha_para_editar(p_temporada, p_id);
    update public.fichas_documentos set titulo = p_titulo, categoria = p_categoria
    where temporada_id = p_temporada and id = p_id and estado = 'disponible';
    if not found then raise exception 'El documento no está disponible.'; end if;
end;
$$;

-- Ocultar primero, borrar los bytes por Storage, terminar después. Un fallo
-- entre pasos deja una retirada reintentable, nunca un enlace visible roto.
create or replace function privado.iniciar_retirada_documento(p_temporada uuid, p_id uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare
    v_ficha public.fichas_documentos%rowtype;
begin
    v_ficha := privado.ficha_para_editar(p_temporada, p_id);
    update public.fichas_documentos set estado = 'retirando' where id = p_id;
    return v_ficha.ruta;
end;
$$;

create or replace function privado.terminar_retirada_documento(p_temporada uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
    v_ficha public.fichas_documentos%rowtype;
begin
    perform privado.exigir_escritura(p_temporada);
    if not exists (select 1 from public.fichas_documentos where temporada_id = p_temporada and id = p_id) then return; end if;
    v_ficha := privado.ficha_para_editar(p_temporada, p_id);
    if v_ficha.estado <> 'retirando' or exists (select 1 from storage.objects
        where bucket_id = 'documentos-temporada' and name = v_ficha.ruta) then
        raise exception 'Completa la retirada del archivo en Storage.';
    end if;
    delete from public.fichas_documentos where id = p_id;
end;
$$;

-- La política SELECT de las fichas limita también la lectura de objetos. Para
-- INSERT y DELETE, la segunda comprobación se hace después de tomar el bloqueo.
create or replace function privado.permitir_cambio_archivo(p_ruta text, p_subir boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
    v_ficha public.fichas_documentos%rowtype;
begin
    select * into v_ficha from public.fichas_documentos where ruta = p_ruta;
    if not found then return false; end if;
    perform privado.exigir_escritura(v_ficha.temporada_id, false, v_ficha.autor_id);
    select * into v_ficha from public.fichas_documentos where ruta = p_ruta;
    if not found then return false; end if;
    if p_subir then return v_ficha.estado = 'pendiente' and v_ficha.autor_id = auth.uid(); end if;
    return v_ficha.estado = 'retirando';
end;
$$;
revoke all on function privado.permitir_cambio_archivo(text, boolean) from public, anon, authenticated;
grant execute on function privado.permitir_cambio_archivo(text, boolean) to authenticated;

drop policy if exists squadra_descargar on storage.objects;
create policy squadra_descargar on storage.objects for select to authenticated using (
    bucket_id = 'documentos-temporada' and exists (select 1 from public.fichas_documentos f where f.ruta = name)
);
drop policy if exists squadra_subir on storage.objects;
create policy squadra_subir on storage.objects for insert to authenticated with check (
    bucket_id = 'documentos-temporada' and privado.permitir_cambio_archivo(name, true)
);
drop policy if exists squadra_retirar on storage.objects;
create policy squadra_retirar on storage.objects for delete to authenticated using (
    bucket_id = 'documentos-temporada' and privado.permitir_cambio_archivo(name, false)
);

create or replace function public.preparar_documento(p_temporada uuid, p_id uuid, p_titulo text, p_categoria text, p_tipo_mime text, p_tamano_bytes bigint)
returns text language sql volatile security invoker set search_path = ''
as $$ select privado.preparar_documento(p_temporada, p_id, p_titulo, p_categoria, p_tipo_mime, p_tamano_bytes) $$;
revoke all on function privado.preparar_documento(uuid, uuid, text, text, text, bigint), public.preparar_documento(uuid, uuid, text, text, text, bigint) from public, anon, authenticated;
grant execute on function privado.preparar_documento(uuid, uuid, text, text, text, bigint), public.preparar_documento(uuid, uuid, text, text, text, bigint) to authenticated;

create or replace function public.confirmar_documento(p_temporada uuid, p_id uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.confirmar_documento(p_temporada, p_id) $$;
revoke all on function privado.confirmar_documento(uuid, uuid), public.confirmar_documento(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.confirmar_documento(uuid, uuid), public.confirmar_documento(uuid, uuid) to authenticated;

create or replace function public.editar_documento(p_temporada uuid, p_id uuid, p_titulo text, p_categoria text)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.editar_documento(p_temporada, p_id, p_titulo, p_categoria) $$;
revoke all on function privado.editar_documento(uuid, uuid, text, text), public.editar_documento(uuid, uuid, text, text) from public, anon, authenticated;
grant execute on function privado.editar_documento(uuid, uuid, text, text), public.editar_documento(uuid, uuid, text, text) to authenticated;

create or replace function public.iniciar_retirada_documento(p_temporada uuid, p_id uuid)
returns text language sql volatile security invoker set search_path = ''
as $$ select privado.iniciar_retirada_documento(p_temporada, p_id) $$;
revoke all on function privado.iniciar_retirada_documento(uuid, uuid), public.iniciar_retirada_documento(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.iniciar_retirada_documento(uuid, uuid), public.iniciar_retirada_documento(uuid, uuid) to authenticated;

create or replace function public.terminar_retirada_documento(p_temporada uuid, p_id uuid)
returns void language sql volatile security invoker set search_path = ''
as $$ select privado.terminar_retirada_documento(p_temporada, p_id) $$;
revoke all on function privado.terminar_retirada_documento(uuid, uuid), public.terminar_retirada_documento(uuid, uuid) from public, anon, authenticated;
grant execute on function privado.terminar_retirada_documento(uuid, uuid), public.terminar_retirada_documento(uuid, uuid) to authenticated;

commit;
