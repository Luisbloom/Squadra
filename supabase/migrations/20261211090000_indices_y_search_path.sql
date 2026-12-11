-- Revisión final: avisos del asesor de Supabase.

-- Las columnas calculadas de la agenda (lista_convocados, lista_espera,
-- titulares_partido, mvp_partido) siguen sin search_path fijo a propósito:
-- con SET, Postgres no las integra en la consulta y la agenda se vuelve
-- mucho más lenta (auditoría 360, H-05 y H-20). Solo llaman a funciones de
-- `privado` con el esquema escrito.

-- Claves foráneas sin índice que las cubra (unindexed_foreign_keys): al
-- borrar una actividad o una cuenta, Postgres busca las filas que dependen.
create index if not exists asistencias_por_actividad
  on public.asistencias (temporada_id, actividad_id);
create index if not exists actas_por_temporada
  on public.actas (temporada_id, actividad_id);
create index if not exists registro_admin_por_admin
  on privado.registro_admin (admin_id);
