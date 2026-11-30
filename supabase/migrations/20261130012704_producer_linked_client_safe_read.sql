-- ADR-069, fase 1: leitura do cadastro vinculado só com campos de contato.
--
-- A policy `clients_select_linked_producer` entrega a linha inteira, com
-- `observacoes` e `perfil_*`, que são do consultor. RLS não restringe
-- colunas. Esta função é o caminho novo. Ela não remove a policy: apps
-- instalados ainda leem a tabela direto. A remoção é a fase 2, em
-- `supabase/pending/`.

create or replace function public.get_linked_client(p_client_id uuid)
returns table (
  id uuid,
  nome text,
  name text,
  telefone text,
  phone text,
  email text,
  cidade text,
  city text,
  uf text,
  state text
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.nome, c.name, c.telefone, c.phone, c.email,
         c.cidade, c.city, c.uf, c.state
  from public.clients c
  where c.id = p_client_id
    and exists (
      select 1
      from public.producer_client_links l
      where l.client_id = c.id
        and l.producer_user_id = auth.uid()
        and l.status = 'active'
    );
$$;

revoke all on function public.get_linked_client(uuid) from public, anon;
grant execute on function public.get_linked_client(uuid) to authenticated;

notify pgrst, 'reload schema';
