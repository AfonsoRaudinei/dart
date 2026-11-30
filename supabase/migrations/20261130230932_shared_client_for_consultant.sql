-- ADR-071: o consultor que recebe um cliente vê a identificação e quem
-- compartilhou. Observações e perfil de atendimento ficam com o dono.
--
-- Devolve linha só para quem tem perfil de consultor e vínculo ativo, e só
-- quando o cliente é de quem gerou o convite. Produtor recebe vazio e segue
-- em get_linked_client (ADR-069).

create or replace function public.get_shared_client_for_consultant(
  p_client_id uuid
)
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
  state text,
  documento text,
  compartilhado_por text
)
language sql
stable
security definer
set search_path = ''
as $$
  select c.id, c.nome, c.name, c.telefone, c.phone, c.email,
         c.cidade, c.city, c.uf, c.state,
         coalesce(
           nullif(btrim(c.cpf_cnpj), ''),
           nullif(btrim(c.documento), ''),
           nullif(btrim(c.document), '')
         ),
         (select nullif(btrim(dono.name), '')
            from public.perfis dono
           where dono.id = l.consultor_user_id)
    from public.clients c
    join public.producer_client_links l
      on l.client_id = c.id
     and l.consultor_user_id = c.user_id
     and l.producer_user_id = auth.uid()
     and l.status = 'active'
   where c.id = p_client_id
     and c.deleted_at is null
     and exists (
       select 1
         from public.perfis eu
        where eu.id = auth.uid()
          and lower(eu.role) = 'consultor'
     )
   limit 1;
$$;

revoke all on function public.get_shared_client_for_consultant(uuid)
  from public, anon;
grant execute on function public.get_shared_client_for_consultant(uuid)
  to authenticated;

notify pgrst, 'reload schema';
