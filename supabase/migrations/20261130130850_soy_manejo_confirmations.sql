-- Confirmações do manejo da soja, por produtor e consultor. ADR-068.
--
-- Só acrescenta: corrigir uma resposta cria outra linha. Não há update nem
-- delete. Quem respondeu, o nome e o papel são preenchidos pelo servidor.

create table if not exists public.soy_manejo_confirmations (
  id uuid primary key,
  -- Id do talhão original em public.drawings (nunca o `vinc_` do produtor).
  drawing_id text not null,
  cycle_key text not null,
  stage text not null check (stage in (
    'emergencia', 'posEmergente', 'fungicida1', 'fungicida2', 'fungicida3',
    'fungicida4', 'dessecacao', 'colheita'
  )),
  done boolean not null,
  done_date date,
  reason text check (reason is null or char_length(reason) <= 200),
  answered_by uuid not null references auth.users(id) on delete cascade,
  answered_by_name text not null default '',
  answered_by_role text not null default '',
  answered_at timestamptz not null,
  created_at timestamptz not null default now(),
  check (done = (done_date is not null))
);

create index if not exists idx_soy_manejo_confirmations_drawing
  on public.soy_manejo_confirmations (drawing_id);

-- Dono do talhão (consultor, ou produtor na propriedade própria) ou produtor
-- com vínculo ativo que libera talhões. Mesma regra de leitura de `drawings`.
create or replace function public.can_access_soy_manejo(p_drawing_id text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
      from public.drawings d
     where d.id = p_drawing_id
       and (
         d.user_id = auth.uid()
         or exists (
           select 1
             from public.producer_client_links l
            where l.producer_user_id = auth.uid()
              and l.status = 'active'
              and l.share_fields
              and l.client_id::text = coalesce(d.properties ->> 'cliente_id', '')
         )
       )
  );
$$;

revoke all on function public.can_access_soy_manejo(text) from public;
revoke all on function public.can_access_soy_manejo(text) from anon;
grant execute on function public.can_access_soy_manejo(text) to authenticated;

create or replace function public.fill_soy_manejo_author()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.answered_by := auth.uid();
  select coalesce(p.name, ''), lower(coalesce(p.role, ''))
    into new.answered_by_name, new.answered_by_role
    from public.perfis p
   where p.id = auth.uid();
  new.answered_by_name := coalesce(new.answered_by_name, '');
  new.answered_by_role := coalesce(new.answered_by_role, '');
  return new;
end;
$$;

revoke all on function public.fill_soy_manejo_author()
  from public, anon, authenticated;

drop trigger if exists soy_manejo_confirmations_author
  on public.soy_manejo_confirmations;
create trigger soy_manejo_confirmations_author
  before insert on public.soy_manejo_confirmations
  for each row execute function public.fill_soy_manejo_author();

alter table public.soy_manejo_confirmations enable row level security;

drop policy if exists soy_manejo_confirmations_select
  on public.soy_manejo_confirmations;
create policy soy_manejo_confirmations_select
  on public.soy_manejo_confirmations
  for select to authenticated
  using (public.can_access_soy_manejo(drawing_id));

drop policy if exists soy_manejo_confirmations_insert
  on public.soy_manejo_confirmations;
create policy soy_manejo_confirmations_insert
  on public.soy_manejo_confirmations
  for insert to authenticated
  with check (
    answered_by = auth.uid()
    and public.can_access_soy_manejo(drawing_id)
  );

revoke all on public.soy_manejo_confirmations from anon, authenticated;
grant select, insert on public.soy_manejo_confirmations to authenticated;

notify pgrst, 'reload schema';
