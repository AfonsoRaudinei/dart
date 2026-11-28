-- ADR-066 fase 4 — cota de talhões em public.drawings (paridade cliente).

create or replace function public.drawing_sync_quota_user_is_admin(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    exists (
      select 1
        from public.perfis p
       where p.id = p_user_id
         and lower(coalesce(p.role, '')) = 'admin'
    )
    or exists (
      select 1
        from auth.users u
       where u.id = p_user_id
         and lower(coalesce(u.raw_app_meta_data->>'role', '')) = 'admin'
    );
$$;

comment on function public.drawing_sync_quota_user_is_admin(uuid) is
  'Admin: perfis.role ou app_metadata.role (não user_metadata — endurecimento servidor ADR-066).';

create or replace function public.drawing_sync_quota_limit(p_user_id uuid)
returns int
language sql
stable
security definer
set search_path = public
as $$
  with active_plan as (
    select up.plano
      from public.user_plans up
     where up.user_id = p_user_id
       and up.ativo = true
       and up.expira_em > now()
       and up.plano in ('bronze', 'prata', 'ouro')
     order by
       case up.plano
         when 'ouro' then 3
         when 'prata' then 2
         else 1
       end desc,
       up.expira_em desc
     limit 1
  )
  select case
    when public.drawing_sync_quota_user_is_admin(p_user_id) then null::int
    when not exists (select 1 from active_plan) then 0
    when (select plano from active_plan) = 'ouro' then null::int
    when (select plano from active_plan) = 'prata' then 500
    else 150
  end;
$$;

create or replace function public.drawing_row_counts_for_quota(
  p_id text,
  p_deleted_at timestamptz,
  p_properties jsonb
)
returns boolean
language sql
immutable
as $$
  select
    p_deleted_at is null
    and (
      p_properties @> '{"ativo": true}'::jsonb
      or lower(coalesce(p_properties->>'ativo', 'false')) in ('true', 't', '1', 'yes')
    )
    and p_id not like 'vinc\_%' escape '\'
    and coalesce(p_properties->>'subtipo', '') <> 'vinculo_leitura';
$$;

create or replace function public.drawing_is_exempt(
  p_drawing_id text,
  p_user_id uuid,
  p_cliente_id text default null
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    exists (
      select 1
        from public.marketing_cases mc
       where mc.drawing_id = p_drawing_id
         and mc.user_id = p_user_id
         and mc.status = 'published'
         and mc.deletado_em is null
    )
    or (
      p_cliente_id is not null
      and btrim(p_cliente_id) <> ''
      and exists (
        select 1
          from public.producer_client_links l
         where l.consultor_user_id = p_user_id
           and l.status = 'active'
           and l.share_fields
           and l.client_id::text = p_cliente_id
      )
    );
$$;

create or replace function public.drawing_quota_occupancy(p_user_id uuid)
returns int
language sql
stable
security definer
set search_path = public
as $$
  select count(*)::int
    from public.drawings d
   where d.user_id = p_user_id
     and public.drawing_row_counts_for_quota(d.id, d.deleted_at, d.properties)
     and not public.drawing_is_exempt(
           d.id,
           p_user_id,
           d.properties->>'cliente_id'
         );
$$;

create or replace function public.drawings_enforce_sync_quota()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_limit int;
  v_occupied int;
begin
  if not public.drawing_row_counts_for_quota(NEW.id, NEW.deleted_at, NEW.properties) then
    return NEW;
  end if;

  if public.drawing_is_exempt(
    NEW.id,
    NEW.user_id,
    NEW.properties->>'cliente_id'
  ) then
    return NEW;
  end if;

  -- PostgREST upsert: BEFORE INSERT dispara antes do ON CONFLICT DO UPDATE.
  if tg_op = 'INSERT' and exists (
    select 1
      from public.drawings d
     where d.id = NEW.id
       and d.user_id = NEW.user_id
       and d.deleted_at is null
  ) then
    return NEW;
  end if;

  if tg_op = 'UPDATE' and OLD.deleted_at is null and NEW.deleted_at is null then
    return NEW;
  end if;

  perform pg_advisory_xact_lock(hashtext(NEW.user_id::text));

  v_limit := public.drawing_sync_quota_limit(NEW.user_id);
  if v_limit is null then
    return NEW;
  end if;

  if v_limit = 0 then
    raise exception 'drawing_sync_quota: quota limit 0 for user %', NEW.user_id
      using errcode = 'P0001';
  end if;

  v_occupied := public.drawing_quota_occupancy(NEW.user_id);

  if v_occupied >= v_limit then
    raise exception 'drawing_sync_quota: quota_exceeded (limit %, occupied %)',
      v_limit,
      v_occupied
      using errcode = 'P0001';
  end if;

  return NEW;
end;
$$;

drop trigger if exists drawings_enforce_sync_quota on public.drawings;

create trigger drawings_enforce_sync_quota
  before insert or update on public.drawings
  for each row
  execute function public.drawings_enforce_sync_quota();

revoke execute on function public.drawing_sync_quota_user_is_admin(uuid) from public, anon, authenticated;
revoke execute on function public.drawing_sync_quota_limit(uuid) from public, anon, authenticated;
revoke execute on function public.drawing_row_counts_for_quota(text, timestamptz, jsonb) from public, anon, authenticated;
revoke execute on function public.drawing_is_exempt(text, uuid, text) from public, anon, authenticated;
revoke execute on function public.drawing_quota_occupancy(uuid) from public, anon, authenticated;
revoke execute on function public.drawings_enforce_sync_quota() from public, anon, authenticated;

notify pgrst, 'reload schema';