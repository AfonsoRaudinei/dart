-- Plantio informado pelo produtor no talhão do consultor. ADR-074
-- Linha privada do produtor: não altera o desenho do consultor.

create table if not exists public.producer_field_plantings (
  user_id uuid not null references auth.users(id) on delete cascade,
  field_id text not null,
  data_plantio text,
  cultivar text,
  ciclo_dias integer check (ciclo_dias is null or ciclo_dias between 30 and 365),
  updated_at timestamptz not null default now(),
  primary key (user_id, field_id)
);

alter table public.producer_field_plantings enable row level security;

drop policy if exists producer_field_plantings_select
  on public.producer_field_plantings;
create policy producer_field_plantings_select
  on public.producer_field_plantings
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists producer_field_plantings_insert
  on public.producer_field_plantings;
create policy producer_field_plantings_insert
  on public.producer_field_plantings
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists producer_field_plantings_update
  on public.producer_field_plantings;
create policy producer_field_plantings_update
  on public.producer_field_plantings
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Sem delete: limpar um campo grava null.
grant select, insert, update on public.producer_field_plantings to authenticated;
