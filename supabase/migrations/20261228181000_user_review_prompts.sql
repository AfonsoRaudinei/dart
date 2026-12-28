-- Pedido de avaliação na App Store (ADR-085).
-- O aparelho grava visitas, tentativa nativa e abertura da ficha.
-- last_push_sent_at só o service role atualiza, depois do envio APNs.
-- Cron diário chama review-push. Sem pg_cron, vault ou pg_net a tabela
-- ainda nasce: o job fica de fora.

create table if not exists public.user_review_prompts (
  user_id uuid primary key references auth.users (id) on delete cascade,
  completed_visits int not null default 0,
  last_native_attempt_at timestamptz,
  last_push_sent_at timestamptz,
  store_listing_opened_at timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.user_review_prompts enable row level security;

drop policy if exists user_review_prompts_select_own on public.user_review_prompts;
create policy user_review_prompts_select_own
  on public.user_review_prompts
  for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists user_review_prompts_insert_own on public.user_review_prompts;
create policy user_review_prompts_insert_own
  on public.user_review_prompts
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists user_review_prompts_update_own on public.user_review_prompts;
create policy user_review_prompts_update_own
  on public.user_review_prompts
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

revoke all on table public.user_review_prompts from public, anon, authenticated;
grant select, insert, update on table public.user_review_prompts to authenticated;

create or replace function public.user_review_prompts_before_update()
returns trigger
language plpgsql
as $$
begin
  if auth.role() = 'authenticated' then
    new.last_push_sent_at := old.last_push_sent_at;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists user_review_prompts_before_update on public.user_review_prompts;
create trigger user_review_prompts_before_update
  before update on public.user_review_prompts
  for each row
  execute function public.user_review_prompts_before_update();

do $$
begin
  begin
    create extension if not exists pg_cron;
  exception
    when others then
      null;
  end;

  begin
    create extension if not exists pg_net;
  exception
    when others then
      null;
  end;

  begin
    if exists (select 1 from pg_extension where extname = 'pg_cron')
       and exists (select 1 from pg_extension where extname = 'pg_net')
       and exists (
         select 1
           from information_schema.tables
          where table_schema = 'vault'
            and table_name = 'decrypted_secrets'
       )
       and not exists (
         select 1 from cron.job where jobname = 'review-push-daily'
       ) then
      perform cron.schedule(
        'review-push-daily',
        '0 12 * * *',
        $cron$
        select net.http_post(
          url := 'https://pyoejhhkjlrjijiviryq.supabase.co/functions/v1/review-push',
          headers := jsonb_build_object(
            'Content-Type', 'application/json',
            'x-review-push-secret', (
              select decrypted_secret
                from vault.decrypted_secrets
               where name = 'review_push_secret'
               limit 1
            )
          ),
          body := '{}'::jsonb
        );
        $cron$
      );
    end if;
  exception
    when others then
      null;
  end;
end $$;

notify pgrst, 'reload schema';
