-- Aviso remoto de pin compartilhado (ADR-071).
-- O aparelho grava o token APNs. O dono da ocorrência pede o envio.
-- Quem recebe é o outro lado do vínculo ativo, com ocorrências liberadas
-- e Bronze+ dos dois. O texto não leva nome de cliente.

create table if not exists public.user_push_devices (
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null,
  token text not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, token),
  constraint user_push_devices_platform_check check (platform in ('ios'))
);

alter table public.user_push_devices enable row level security;

drop policy if exists user_push_devices_own on public.user_push_devices;
create policy user_push_devices_own
  on public.user_push_devices
  for all
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

revoke all on table public.user_push_devices from public, anon, authenticated;
grant select, insert, update, delete on table public.user_push_devices to authenticated;

create table if not exists public.pin_push_sent (
  occurrence_id text primary key,
  sent_at timestamptz not null default now()
);

alter table public.pin_push_sent enable row level security;

revoke all on table public.pin_push_sent from public, anon, authenticated;

create or replace function public.shared_pin_push_recipients(p_occurrence_id text)
returns table (user_id uuid)
language sql
stable
security definer
set search_path = public
as $$
  select distinct link.producer_user_id
    from public.occurrences o
    join public.producer_client_links link
      on link.status = 'active'
     and link.share_occurrences
     and link.producer_user_id is not null
     and link.producer_user_id <> o.user_id
     and public.consultor_pode_compartilhar_ocorrencias(link.consultor_user_id)
     and public.consultor_pode_compartilhar_ocorrencias(link.producer_user_id)
     and (
       link.client_id = o.client_id
       or exists (
         select 1
           from public.farms f
           join public.fields fi on fi.fazenda_id = f.id
          where f.cliente_id = link.client_id
            and fi.id::text = o.field_id
            and f.deleted_at is null
            and fi.deleted_at is null
       )
     )
   where o.id::text = p_occurrence_id
     and o.deleted_at is null
     and link.producer_user_id is not null;
$$;

revoke all on function public.shared_pin_push_recipients(text) from public, anon, authenticated;
grant execute on function public.shared_pin_push_recipients(text) to service_role;

notify pgrst, 'reload schema';
