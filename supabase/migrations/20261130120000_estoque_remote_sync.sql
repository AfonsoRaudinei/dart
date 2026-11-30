-- ADR-067 — espelho remoto do estoque do produtor.
-- Sem DELETE físico. Sem policy anônima. Sem FK entre as tabelas.

create table if not exists public.estoque_itens (
  id uuid primary key,
  user_id uuid not null references auth.users(id),
  nome text not null,
  tipo text not null,
  unidade text not null,
  validade date,
  indicacao text,
  dose text,
  valor_unitario numeric,
  observacao text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  sync_status text not null default 'pending_sync',
  deleted_at timestamptz
);

create table if not exists public.estoque_movimentos (
  id uuid primary key,
  user_id uuid not null references auth.users(id),
  item_id uuid not null,
  direcao text not null,
  quantidade numeric not null,
  data date not null,
  valor_total numeric,
  observacao text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  sync_status text not null default 'pending_sync',
  deleted_at timestamptz,
  constraint estoque_movimentos_direcao_check
    check (direcao in ('entrada', 'saida')),
  constraint estoque_movimentos_quantidade_check
    check (quantidade > 0)
);

create index if not exists idx_estoque_itens_user
  on public.estoque_itens(user_id);

create index if not exists idx_estoque_movimentos_user
  on public.estoque_movimentos(user_id, item_id);

alter table public.estoque_itens enable row level security;
alter table public.estoque_movimentos enable row level security;

drop policy if exists "estoque_itens_select_own" on public.estoque_itens;
drop policy if exists "estoque_itens_insert_own" on public.estoque_itens;
drop policy if exists "estoque_itens_update_own" on public.estoque_itens;

create policy "estoque_itens_select_own"
  on public.estoque_itens for select to authenticated
  using (user_id = auth.uid());
create policy "estoque_itens_insert_own"
  on public.estoque_itens for insert to authenticated
  with check (user_id = auth.uid());
create policy "estoque_itens_update_own"
  on public.estoque_itens for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "estoque_movimentos_select_own" on public.estoque_movimentos;
drop policy if exists "estoque_movimentos_insert_own" on public.estoque_movimentos;
drop policy if exists "estoque_movimentos_update_own" on public.estoque_movimentos;

create policy "estoque_movimentos_select_own"
  on public.estoque_movimentos for select to authenticated
  using (user_id = auth.uid());
create policy "estoque_movimentos_insert_own"
  on public.estoque_movimentos for insert to authenticated
  with check (user_id = auth.uid());
create policy "estoque_movimentos_update_own"
  on public.estoque_movimentos for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

grant select, insert, update on public.estoque_itens to authenticated;
grant select, insert, update on public.estoque_movimentos to authenticated;
