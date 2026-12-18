alter table if exists public.occurrences
  add column if not exists group_id text;

create index if not exists idx_occurrences_group_id
  on public.occurrences (group_id);