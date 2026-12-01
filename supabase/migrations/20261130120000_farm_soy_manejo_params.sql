-- Parâmetros de manejo da soja por fazenda (produtor). ADR-066

create table if not exists public.farm_soy_manejo_params (
  id uuid primary key,
  farm_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  emergencia_dias integer not null default 5,
  pos_emergente_dias integer not null default 25,
  fung_primeiro_dias integer not null default 5,
  fung_intervalo_dias integer not null default 15,
  colheita_antecipacao_dias integer not null default 5,
  updated_at timestamptz not null default now(),
  sync_status text not null default 'synced',
  unique (user_id, farm_id)
);

alter table public.farm_soy_manejo_params enable row level security;

drop policy if exists farm_soy_manejo_params_select
  on public.farm_soy_manejo_params;
create policy farm_soy_manejo_params_select
  on public.farm_soy_manejo_params
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists farm_soy_manejo_params_insert
  on public.farm_soy_manejo_params;
create policy farm_soy_manejo_params_insert
  on public.farm_soy_manejo_params
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists farm_soy_manejo_params_update
  on public.farm_soy_manejo_params;
create policy farm_soy_manejo_params_update
  on public.farm_soy_manejo_params
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists farm_soy_manejo_params_delete
  on public.farm_soy_manejo_params;
create policy farm_soy_manejo_params_delete
  on public.farm_soy_manejo_params
  for delete to authenticated
  using (user_id = auth.uid());

grant select, insert, update, delete on public.farm_soy_manejo_params to authenticated;