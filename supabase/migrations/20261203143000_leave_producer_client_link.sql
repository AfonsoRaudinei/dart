-- Quem recebeu o código sai do compartilhamento.
-- Só a própria linha ativa muda para revoked. Cliente, fazenda, talhão
-- e desenho do dono não são alterados.

create or replace function public.leave_producer_client_link(p_link_id uuid)
returns public.producer_client_links
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_link public.producer_client_links;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  update public.producer_client_links
     set status = 'revoked',
         updated_at = now()
   where id = p_link_id
     and producer_user_id = auth.uid()
     and status = 'active'
   returning * into v_link;

  if not found then
    raise exception 'link_not_found';
  end if;

  return v_link;
end;
$$;

revoke all on function public.leave_producer_client_link(uuid) from public, anon;
grant execute on function public.leave_producer_client_link(uuid) to authenticated;

notify pgrst, 'reload schema';
