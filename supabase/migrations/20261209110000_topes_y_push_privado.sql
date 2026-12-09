-- Revisión de seguridad del 09/12.
-- 1) Topes de longitud en los textos libres: hasta ahora un responsable podía
--    guardar un nombre de 100.000 caracteres o un concepto de 1 MB llamando a
--    la API directamente, y eso viaja después a los correos, al PDF y a cada
--    móvil del equipo. Los formularios aplican los mismos topes.
-- 2) Las funciones de avisos push pasan a privado con un envoltorio invocador
--    en public, como el resto de escrituras (quita 5 avisos del asesor).

alter table public.temporadas
    add constraint temporadas_nombre_tope check (char_length(nombre) <= 120),
    add constraint temporadas_equipo_tope check (char_length(nombre_equipo) <= 120),
    add constraint temporadas_sede_tope check (char_length(sede) <= 120),
    add constraint temporadas_descripcion_tope check (char_length(descripcion) <= 1000);

alter table public.actividades
    add constraint actividades_titulo_tope check (char_length(titulo) <= 120),
    add constraint actividades_pabellon_tope check (char_length(pabellon) <= 120),
    add constraint actividades_direccion_tope check (char_length(direccion) <= 200),
    add constraint actividades_notas_tope check (char_length(notas) <= 1000),
    add constraint actividades_equipamiento_tope check (char_length(notas_equipamiento) <= 1000);

alter table public.cuotas add constraint cuotas_concepto_tope check (char_length(concepto) <= 120);
alter table public.gastos add constraint gastos_concepto_tope check (char_length(concepto) <= 120);
-- «Devolución a » + un nombre de hasta 100 caracteres.
alter table public.salidas_caja add constraint salidas_concepto_tope check (char_length(concepto) <= 200);
alter table public.fichas_documentos add constraint fichas_titulo_tope check (char_length(titulo) <= 120);
alter table public.invitaciones add constraint invitaciones_correo_tope check (char_length(correo) <= 254);

-- Avisos push: el cuerpo no cambia, solo de esquema.
alter function public.activar_push(text, text, text) set schema privado;
alter function public.activar_push_android(text) set schema privado;
alter function public.clave_push() set schema privado;
alter function public.desactivar_push(text) set schema privado;
alter function public.push_activo(text) set schema privado;

create function public.activar_push(p_endpoint text, p_p256dh text, p_auth text) returns void
language sql security invoker set search_path = ''
as $$ select privado.activar_push(p_endpoint, p_p256dh, p_auth) $$;

create function public.activar_push_android(p_token text) returns void
language sql security invoker set search_path = ''
as $$ select privado.activar_push_android(p_token) $$;

create function public.clave_push() returns text
language sql stable security invoker set search_path = ''
as $$ select privado.clave_push() $$;

create function public.desactivar_push(p_endpoint text) returns void
language sql security invoker set search_path = ''
as $$ select privado.desactivar_push(p_endpoint) $$;

create function public.push_activo(p_endpoint text) returns boolean
language sql stable security invoker set search_path = ''
as $$ select privado.push_activo(p_endpoint) $$;

revoke all on function
    privado.activar_push(text, text, text), privado.activar_push_android(text), privado.clave_push(),
    privado.desactivar_push(text), privado.push_activo(text),
    public.activar_push(text, text, text), public.activar_push_android(text), public.clave_push(),
    public.desactivar_push(text), public.push_activo(text)
from public, anon;
grant execute on function
    privado.activar_push(text, text, text), privado.activar_push_android(text), privado.clave_push(),
    privado.desactivar_push(text), privado.push_activo(text),
    public.activar_push(text, text, text), public.activar_push_android(text), public.clave_push(),
    public.desactivar_push(text), public.push_activo(text)
to authenticated;
