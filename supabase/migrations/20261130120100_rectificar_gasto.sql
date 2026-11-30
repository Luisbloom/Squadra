begin;

alter table public.gastos add column revision integer not null default 0;
-- Los gastos anteriores a esta migración carecen de fecha de alta fiable.
alter table public.gastos add column registrado_el timestamptz;
alter table public.gastos alter column registrado_el set default now();

create table public.rectificaciones_gasto (
    operacion uuid primary key,
    temporada_id uuid not null,
    gasto_id uuid not null,
    revision integer not null,
    actor uuid not null,
    fecha timestamptz not null default now(),
    anterior jsonb not null,
    solicitud jsonb not null,
    unique (temporada_id, gasto_id, revision),
    foreign key (temporada_id, gasto_id) references public.gastos(temporada_id,id) on delete cascade
);
alter table public.rectificaciones_gasto enable row level security;
revoke all on public.rectificaciones_gasto from public, anon, authenticated;
grant select on public.rectificaciones_gasto to authenticated;
create policy historial_para_miembros on public.rectificaciones_gasto
    for select to authenticated using (privado.mi_rol(temporada_id) is not null);

create function privado.rectificar_gasto(
    p_temporada uuid, p_id uuid, p_revision integer, p_operacion uuid, p_concepto text,
    p_importe_centimos bigint, p_fecha date, p_categoria text, p_pagador uuid,
    p_participantes uuid[], p_importes bigint[]
) returns void language plpgsql security definer set search_path = '' as $$
declare
    original public.gastos%rowtype;
    intento public.rectificaciones_gasto%rowtype;
    solicitud_actual jsonb := jsonb_build_array(p_revision, p_concepto, p_importe_centimos,
        p_fecha, p_categoria, p_pagador, p_participantes, p_importes);
    reparto_anterior jsonb;
    cantidad integer := cardinality(p_participantes);
begin
    -- El mismo bloqueo de temporada serializa rectificaciones, cobros y devoluciones.
    perform privado.exigir_escritura(p_temporada);
    select * into original from public.gastos where temporada_id=p_temporada and id=p_id;
    if not found then raise exception 'El gasto ya no existe.'; end if;
    perform privado.exigir_escritura(p_temporada, false, original.autor_id);
    select * into intento from public.rectificaciones_gasto where operacion=p_operacion;
    if found then
        if intento.gasto_id = p_id and intento.actor = auth.uid() and intento.solicitud = solicitud_actual then return; end if;
        raise exception 'Ya se registró otra rectificación. Vuelve a abrir el gasto.';
    end if;
    if original.revision is distinct from p_revision then
        raise exception 'El gasto ha cambiado. Vuelve a abrirlo antes de rectificar.';
    end if;
    if p_importe_centimos is null or p_importe_centimos <= 0 then raise exception 'El importe debe ser positivo.'; end if;
    if coalesce(cantidad,0) = 0 or array_ndims(p_participantes) <> 1 then raise exception 'Selecciona al menos un participante.'; end if;
    if (select count(*) from public.miembros where temporada_id=p_temporada and usuario_id=any(p_participantes)) <> cantidad then
        raise exception 'El reparto debe contener miembros distintos de esta temporada.';
    end if;
    if p_importes is not null and (array_ndims(p_importes) is distinct from 1 or cardinality(p_importes) <> cantidad
        or exists(select 1 from unnest(p_importes) n where n is null or n < 0)
        or (select sum(n) from unnest(p_importes) n) <> p_importe_centimos) then
        raise exception 'Los importes del reparto deben sumar exactamente el total.';
    end if;

    select jsonb_agg(to_jsonb(r) order by orden) into reparto_anterior
        from public.repartos r where gasto_id=p_id;
    insert into public.rectificaciones_gasto(operacion,temporada_id,gasto_id,revision,actor,anterior,solicitud)
        values(p_operacion,p_temporada,p_id,p_revision,auth.uid(),
               to_jsonb(original) || jsonb_build_object('repartos',reparto_anterior),solicitud_actual);
    update public.gastos set concepto=p_concepto, importe_centimos=p_importe_centimos,
        fecha=p_fecha, categoria=p_categoria, pagador_id=p_pagador, revision=revision+1,
        modalidad=case when p_importes is null then 'iguales' else 'personalizado' end
        where id=p_id;
    delete from public.repartos where gasto_id=p_id;
    insert into public.repartos(temporada_id,gasto_id,usuario_id,orden,importe_centimos)
        select p_temporada,p_id,persona,posicion,case when p_importes is not null then importe
            else p_importe_centimos / cantidad + case when posicion <= p_importe_centimos % cantidad then 1 else 0 end end
        from unnest(p_participantes,p_importes) with ordinality as lista(persona,importe,posicion);

    -- Los importes ya confirmados siguen en el saldo. Protegemos las reservas
    -- abiertas si el cambio reduce el crédito o la deuda que las respaldaba.
    if exists (
        with cambios as (
            select usuario, sum(diferencia) as diferencia from (
                select original.pagador_id as usuario, -original.importe_centimos as diferencia
                union all select p_pagador, p_importe_centimos
                union all select usuario_id, importe_centimos from jsonb_to_recordset(reparto_anterior) as r(usuario_id uuid, importe_centimos bigint)
                union all select usuario_id, -importe_centimos from public.repartos where gasto_id=p_id
            ) partidas group by usuario
        )
        select 1 from cambios c join public.saldos s on s.temporada_id=p_temporada and s.usuario_id=c.usuario
        where (c.diferencia <> 0 and (
            exists(select 1 from public.cuotas q join public.pagos p on p.cuota_id=q.id
                   where q.temporada_id=p_temporada and q.de_saldo and p.de_id=c.usuario
                     and p.estado='confirmado' and q.creada_el >= coalesce(original.registrado_el,'-infinity'::timestamptz))
            or exists(select 1 from public.salidas_caja x where x.temporada_id=p_temporada
                     and x.beneficiario_id=c.usuario and x.confirmada_el is not null and x.anulada_el is null
                     and x.creada_el >= coalesce(original.registrado_el,'-infinity'::timestamptz))
        )) or (c.diferencia > 0 and greatest(-s.saldo_centimos,0) < (
            select sum(cc.importe_centimos) from public.cargos_cuota cc join public.cuotas q on q.id=cc.cuota_id
            where q.temporada_id=p_temporada and q.de_saldo and cc.usuario_id=c.usuario
                and not exists(select 1 from public.pagos p where p.cuota_id=q.id and p.de_id=c.usuario and p.estado='confirmado')
        )) or (c.diferencia < 0 and greatest(s.saldo_centimos,0) < (
            select sum(x.importe_centimos) from public.salidas_caja x where x.temporada_id=p_temporada
                and x.beneficiario_id=c.usuario and x.confirmada_el is null and x.anulada_el is null
        ))
    ) then raise exception 'Hay cobros o devoluciones vinculados al saldo que quieres cambiar.'; end if;
end;
$$;

create function public.rectificar_gasto(
    p_temporada uuid, p_id uuid, p_revision integer, p_operacion uuid, p_concepto text,
    p_importe_centimos bigint, p_fecha date, p_categoria text, p_pagador uuid,
    p_participantes uuid[], p_importes bigint[]
) returns void language sql volatile security invoker set search_path = '' as $$
    select privado.rectificar_gasto(p_temporada,p_id,p_revision,p_operacion,p_concepto,
        p_importe_centimos,p_fecha,p_categoria,p_pagador,p_participantes,p_importes)
$$;
revoke all on function privado.rectificar_gasto(uuid,uuid,integer,uuid,text,bigint,date,text,uuid,uuid[],bigint[]),
    public.rectificar_gasto(uuid,uuid,integer,uuid,text,bigint,date,text,uuid,uuid[],bigint[]) from public,anon,authenticated;
grant execute on function privado.rectificar_gasto(uuid,uuid,integer,uuid,text,bigint,date,text,uuid,uuid[],bigint[]),
    public.rectificar_gasto(uuid,uuid,integer,uuid,text,bigint,date,text,uuid,uuid[],bigint[]) to authenticated;
commit;
