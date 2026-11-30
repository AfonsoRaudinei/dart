-- Apps até a 1.38.0+361 enviam a ocorrência sem `created_at`, que é NOT NULL
-- sem default: todo insert voltava 400. Quando o campo não vem, usa a data da
-- última alteração enviada pelo aparelho; sem ela, a hora do envio.

create or replace function public.occurrences_fill_created_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.created_at is null then
    new.created_at := coalesce(new.updated_at, now());
  end if;
  return new;
end;
$$;

drop trigger if exists occurrences_fill_created_at on public.occurrences;

create trigger occurrences_fill_created_at
  before insert on public.occurrences
  for each row execute function public.occurrences_fill_created_at();
