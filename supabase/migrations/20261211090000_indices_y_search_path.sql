-- Revisión final: avisos del asesor de Supabase.

-- Columnas calculadas de la agenda: solo llaman a funciones de `privado` con
-- el esquema escrito, pero sin search_path fijo el asesor las marca
-- (function_search_path_mutable).
alter function public.lista_convocados(public.actividades) set search_path = '';
alter function public.lista_espera(public.actividades) set search_path = '';
alter function public.titulares_partido(public.actividades) set search_path = '';
alter function public.mvp_partido(public.actividades) set search_path = '';

-- Claves foráneas sin índice que las cubra (unindexed_foreign_keys): al
-- borrar una actividad o una cuenta, Postgres busca las filas que dependen.
create index if not exists asistencias_por_actividad
  on public.asistencias (temporada_id, actividad_id);
create index if not exists actas_por_temporada
  on public.actas (temporada_id, actividad_id);
create index if not exists registro_admin_por_admin
  on privado.registro_admin (admin_id);
