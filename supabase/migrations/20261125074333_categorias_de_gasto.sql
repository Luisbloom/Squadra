-- Más categorías de gasto para un equipo: arbitraje, equipaciones y otros.
alter table public.gastos drop constraint if exists gastos_categoria_check;
alter table public.gastos add constraint gastos_categoria_check check (categoria in
    ('alquiler_pista','inscripcion','arbitraje','equipaciones','balones','transporte','otros'));
