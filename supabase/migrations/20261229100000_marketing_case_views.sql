-- ============================================================
-- SoloForte — Visualizações dos cases (ADR-086)
-- Conta pessoas, não aberturas. A tabela só é lida e escrita pelas
-- duas funções abaixo: não há policy nem grant direto.
-- ============================================================

create table if not exists public.marketing_case_views (
  id              uuid primary key default gen_random_uuid(),
  case_id         uuid not null references public.marketing_cases(id) on delete cascade,
  viewer_user_id  uuid references auth.users(id) on delete cascade,
  device_id       uuid not null,
  first_viewed_at timestamptz not null default now(),
  last_viewed_at  timestamptz not null default now()
);

create unique index if not exists marketing_case_views_case_viewer_key
  on public.marketing_case_views (case_id, viewer_user_id)
  where viewer_user_id is not null;

create unique index if not exists marketing_case_views_case_device_anon_key
  on public.marketing_case_views (case_id, device_id)
  where viewer_user_id is null;

alter table public.marketing_case_views enable row level security;

revoke all on table public.marketing_case_views from public, anon, authenticated;

create or replace function public.register_marketing_case_view(
  p_case_id uuid,
  p_device_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid          uuid := auth.uid();
  v_owner        uuid;
  v_visibilidade text;
  v_liberado_em  timestamptz;
  v_publico_ate  timestamptz;
  v_first        timestamptz;
begin
  if p_case_id is null or p_device_id is null then
    return;
  end if;

  select mc.user_id, mc.visibilidade, mc.liberado_em, mc.publico_ate
    into v_owner, v_visibilidade, v_liberado_em, v_publico_ate
    from public.marketing_cases mc
   where mc.id = p_case_id
     and mc.status = 'published'
     and mc.ativo is true
     and mc.deletado_em is null;

  if not found then
    return;
  end if;

  if v_uid is null then
    if v_visibilidade is distinct from 'ouro'
       or v_liberado_em is null
       or (v_publico_ate is not null and v_publico_ate <= now()) then
      return;
    end if;

    -- Aparelho que já abriu este case logado não vira um segundo "anônimo".
    if exists (
      select 1
        from public.marketing_case_views v
       where v.case_id = p_case_id
         and v.device_id = p_device_id
         and v.viewer_user_id is not null
    ) then
      return;
    end if;

    insert into public.marketing_case_views (case_id, device_id)
    values (p_case_id, p_device_id)
    on conflict (case_id, device_id) where viewer_user_id is null
    do update set last_viewed_at = now();
    return;
  end if;

  -- O autor é gravado mesmo sem janela pública, para o aparelho dele não
  -- contar como anônimo depois do logout. A leitura exclui essa linha.
  if v_uid is distinct from v_owner and v_liberado_em is null then
    return;
  end if;

  delete from public.marketing_case_views v
   where v.case_id = p_case_id
     and v.device_id = p_device_id
     and v.viewer_user_id is null
  returning v.first_viewed_at into v_first;

  insert into public.marketing_case_views as v (
    case_id, viewer_user_id, device_id, first_viewed_at, last_viewed_at
  )
  values (p_case_id, v_uid, p_device_id, coalesce(v_first, now()), now())
  on conflict (case_id, viewer_user_id) where viewer_user_id is not null
  do update set
    device_id       = excluded.device_id,
    first_viewed_at = least(v.first_viewed_at, excluded.first_viewed_at),
    last_viewed_at  = excluded.last_viewed_at;
end;
$$;

revoke all on function public.register_marketing_case_view(uuid, uuid) from public;
grant execute on function public.register_marketing_case_view(uuid, uuid)
  to anon, authenticated;

create or replace function public.get_marketing_case_audience(p_case_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  v_owner     uuid;
  v_anonymous bigint;
  v_viewers   jsonb;
begin
  select mc.user_id
    into v_owner
    from public.marketing_cases mc
   where mc.id = p_case_id;

  if v_uid is null or v_owner is distinct from v_uid then
    return null;
  end if;

  select count(*)
    into v_anonymous
    from public.marketing_case_views v
   where v.case_id = p_case_id
     and v.viewer_user_id is null;

  -- perfis.name pode guardar o e-mail (handle_new_user usa como fallback):
  -- nome com '@' nunca sai daqui.
  select coalesce(
           jsonb_agg(
             jsonb_build_object('name', q.name, 'last_viewed_at', q.last_viewed_at)
             order by q.last_viewed_at desc
           ),
           '[]'::jsonb
         )
    into v_viewers
    from (
      select coalesce(
               nullif(btrim(case when p.name not like '%@%' then p.name end), ''),
               nullif(btrim(
                 case
                   when u.raw_user_meta_data->>'full_name' not like '%@%'
                   then u.raw_user_meta_data->>'full_name'
                 end
               ), ''),
               'Usuário sem nome'
             ) as name,
             v.last_viewed_at
        from public.marketing_case_views v
        left join public.perfis p on p.id = v.viewer_user_id
        left join auth.users u on u.id = v.viewer_user_id
       where v.case_id = p_case_id
         and v.viewer_user_id is not null
         and v.viewer_user_id is distinct from v_owner
    ) q;

  return jsonb_build_object(
    'total', jsonb_array_length(v_viewers) + v_anonymous,
    'anonymous', v_anonymous,
    'viewers', v_viewers
  );
end;
$$;

revoke all on function public.get_marketing_case_audience(uuid) from public, anon;
grant execute on function public.get_marketing_case_audience(uuid) to authenticated;

notify pgrst, 'reload schema';
