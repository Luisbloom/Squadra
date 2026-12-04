-- Auditoría 360, H-21: las políticas llamaban a privado.mi_rol(temporada_id)
-- en cada fila. Una consulta sin filtro de temporada (cualquiera con sesión
-- puede hacerla contra la API) evaluaba la función en las filas de TODOS los
-- equipos para luego descartarlas: 254 ms con 10.000 usuarios, y creciendo con
-- la base de datos. Ahora el conjunto de temporadas del usuario se calcula una
-- vez por consulta y se compara por hash (12 ms). Mismas condiciones que antes:
-- «mi_rol(t) is not null» = «t está entre mis temporadas»; «mi_rol(t) = x» =
-- «t está entre mis temporadas con rol x». mi_rol sigue igual para las RPC.
begin;

create function privado.mis_temporadas(p_roles text[] default null) returns setof uuid
language sql stable security definer set search_path = '' as $$
    select temporada_id from public.miembros
    where usuario_id = (select auth.uid()) and rol is not null
      and (p_roles is null or rol = any (p_roles))
$$;
revoke all on function privado.mis_temporadas(text[]) from public, anon;
grant execute on function privado.mis_temporadas(text[]) to authenticated;

alter policy leer_actas on public.actas using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_actividades on public.actividades using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_cuotas on public.cuotas using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_estadisticas on public.estadisticas_partido using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_gastos on public.gastos using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_miembros on public.miembros using (temporada_id in (select privado.mis_temporadas()));
alter policy historial_para_miembros on public.rectificaciones_gasto using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_repartos on public.repartos using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_salidas_caja on public.salidas_caja using (temporada_id in (select privado.mis_temporadas()));
alter policy leer_temporadas on public.temporadas using (id in (select privado.mis_temporadas()));

alter policy leer_asistencias on public.asistencias using (
    usuario_id = (select auth.uid())
    or temporada_id in (select privado.mis_temporadas(array['propietario', 'editor'])));
alter policy leer_cargos_cuota on public.cargos_cuota using (
    usuario_id = (select auth.uid())
    or temporada_id in (select privado.mis_temporadas(array['propietario'])));
alter policy gestionar_invitaciones on public.invitaciones using (
    temporada_id in (select privado.mis_temporadas(array['propietario'])));
alter policy leer_fichas on public.fichas_documentos using (
    temporada_id in (select privado.mis_temporadas())
    and (estado = 'disponible' or autor_id = (select auth.uid())
         or temporada_id in (select privado.mis_temporadas(array['propietario']))));
alter policy leer_pagos on public.pagos using (
    temporada_id in (select privado.mis_temporadas())
    and (a_id is not null or de_id = (select auth.uid())
         or temporada_id in (select privado.mis_temporadas(array['propietario']))
         or exists (select 1 from public.cuotas q where q.id = pagos.cuota_id and q.de_saldo)));

commit;
