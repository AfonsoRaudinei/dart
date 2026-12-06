-- ADR-071 (adendo de 05/12/2026): o consultor que recebe um cliente não precisa
-- de plano para ver as ocorrências. Quem compartilha continua precisando de
-- Bronze+ (ou admin). Produtor que recebe segue com Bronze+ dos dois lados.

-- 1. O papel passa a decidir uma regra de plano, então o app não pode trocá-lo.
--    Vale só para a chamada direta (authenticated/anon). Cadastro (trigger
--    handle_new_user), exclusão de conta (cascade) e painel rodam com outro
--    usuário do banco e não são afetados. Sem security definer de propósito:
--    current_user precisa ser quem chamou.
create or replace function public.protect_perfis_role()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_old text;
  v_new text;
begin
  if current_user not in ('authenticated', 'anon') then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  -- Apagar e recriar o próprio perfil seria um atalho para trocar o papel.
  if tg_op = 'DELETE' then
    raise exception 'perfil_delete_not_allowed' using errcode = '42501';
  end if;

  v_new := lower(btrim(new.role));

  if tg_op = 'UPDATE' then
    v_old := lower(btrim(old.role));
    if v_new is not distinct from v_old then
      return new;
    end if;
    -- Perfil antigo sem papel válido ainda pode ser completado.
    if v_old in ('produtor', 'consultor', 'admin') then
      raise exception 'role_change_not_allowed' using errcode = '42501';
    end if;
  end if;

  if v_new is null or v_new not in ('produtor', 'consultor') then
    raise exception 'role_change_not_allowed' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke execute on function public.protect_perfis_role()
  from public, anon, authenticated;

drop trigger if exists protect_perfis_role on public.perfis;
create trigger protect_perfis_role
  before insert or update or delete on public.perfis
  for each row execute function public.protect_perfis_role();

-- 2. Quem recebe pode ver: consultor sempre; os demais só com Bronze+.
create or replace function public.vinculo_destinatario_pode_ver_ocorrencias()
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
       where p.id = auth.uid()
         and lower(btrim(p.role)) = 'consultor'
    )
    or public.consultor_pode_compartilhar_ocorrencias(auth.uid());
$$;

revoke all on function public.vinculo_destinatario_pode_ver_ocorrencias()
  from public, anon;
grant execute on function public.vinculo_destinatario_pode_ver_ocorrencias()
  to authenticated;

-- 3. RPC e policy iguais aos de 20261203213000; muda só a checagem de quem recebe.
create or replace function public.list_occurrence_share_client_ids_for_producer()
returns table(client_id uuid)
language sql
stable
security definer
set search_path = public
as $$
  select distinct link.client_id
    from public.producer_client_links link
   where link.producer_user_id = auth.uid()
     and link.status = 'active'
     and link.share_occurrences
     and public.consultor_pode_compartilhar_ocorrencias(link.consultor_user_id)
     and public.vinculo_destinatario_pode_ver_ocorrencias();
$$;

grant execute on function public.list_occurrence_share_client_ids_for_producer() to authenticated;

drop policy if exists occurrences_select_authorized on public.occurrences;
create policy occurrences_select_authorized
  on public.occurrences for select to authenticated
  using (
    auth.uid() = user_id
    or exists (
      select 1
      from public.producer_client_links link
      where link.producer_user_id = auth.uid()
        and link.status = 'active'
        and link.share_occurrences
        and public.consultor_pode_compartilhar_ocorrencias(link.consultor_user_id)
        and public.vinculo_destinatario_pode_ver_ocorrencias()
        and (
          link.client_id = occurrences.client_id
          or exists (
            select 1
              from public.farms f
              join public.fields fi on fi.fazenda_id = f.id
             where f.cliente_id = link.client_id
               and fi.id::text = occurrences.field_id
               and f.deleted_at is null
               and fi.deleted_at is null
          )
        )
    )
  );

notify pgrst, 'reload schema';
