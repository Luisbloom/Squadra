alter table public.temporadas add column escudo text;

create function privado.guardar_escudo(p_temporada uuid, p_imagen text)
returns void language plpgsql security definer set search_path = '' as $$
begin
    perform privado.exigir_escritura(p_temporada, true);
    if p_imagen is null or length(p_imagen) > 131072
       or left(p_imagen, 4) <> '/9j/' then
        raise exception 'El escudo debe ser una imagen JPEG de hasta 96 KB.';
    end if;
    perform decode(p_imagen, 'base64');
    update public.temporadas set escudo = p_imagen where id = p_temporada;
end;
$$;

create function public.guardar_escudo(p_temporada uuid, p_imagen text)
returns void language sql security invoker set search_path = ''
as $$ select privado.guardar_escudo(p_temporada, p_imagen) $$;

revoke all on function privado.guardar_escudo(uuid,text), public.guardar_escudo(uuid,text) from public, anon, authenticated;
grant execute on function privado.guardar_escudo(uuid,text), public.guardar_escudo(uuid,text) to authenticated;
