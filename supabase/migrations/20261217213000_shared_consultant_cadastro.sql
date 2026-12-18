-- ADR-079: consultor vinculado lê o cadastro completo para copiar na própria
-- conta. perfil_* fica de fora. Observações podem vir.
-- Não remove clients_select_linked_producer.

create or replace function public.get_shared_consultant_cadastro(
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
  cpf_cnpj text,
  foto_path text,
  observacoes text,
  data_nascimento text,
  area_total numeric,
  tipo_propriedade text,
  sistema_irrigacao text,
  solo_tipo text,
  regiao_agricola text,
  safra_atual text,
  usa_assistencia_tecnica integer,
  tecnico_responsavel text,
  ativo integer,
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
         c.cpf_cnpj,
         c.foto_path,
         c.observacoes,
         c.data_nascimento,
         c.area_total,
         c.tipo_propriedade,
         c.sistema_irrigacao,
         c.solo_tipo,
         c.regiao_agricola,
         c.safra_atual,
         c.usa_assistencia_tecnica,
         c.tecnico_responsavel,
         c.ativo,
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

revoke all on function public.get_shared_consultant_cadastro(uuid)
  from public, anon;
grant execute on function public.get_shared_consultant_cadastro(uuid)
  to authenticated;

drop policy if exists "client_culturas_select_linked_consultant"
  on public.client_culturas;
create policy "client_culturas_select_linked_consultant"
  on public.client_culturas for select to authenticated
  using (
    exists (
      select 1
        from public.producer_client_links l
        join public.perfis eu on eu.id = auth.uid()
       where l.client_id = client_culturas.client_id
         and l.producer_user_id = auth.uid()
         and l.status = 'active'
         and (l.share_farms or l.share_fields)
         and lower(eu.role) = 'consultor'
    )
  );

-- Leitura já existente para vínculo ativo (produtor ou consultor).
-- Recria só para deixar explícito o recorte das flags; não amplia o produtor.
drop policy if exists "farms_select_linked_producer" on public.farms;
create policy "farms_select_linked_producer"
  on public.farms for select to authenticated
  using (
    exists (
      select 1 from public.producer_client_links l
      where l.client_id = farms.cliente_id
        and l.producer_user_id = auth.uid()
        and l.status = 'active'
        and (l.share_farms or l.share_fields)
    )
  );

drop policy if exists "fields_select_linked_producer" on public.fields;
create policy "fields_select_linked_producer"
  on public.fields for select to authenticated
  using (
    exists (
      select 1
        from public.farms f
        join public.producer_client_links l on l.client_id = f.cliente_id
       where f.id = fields.fazenda_id
         and l.producer_user_id = auth.uid()
        and l.status = 'active'
        and (l.share_fields or l.share_occurrences)
    )
  );

drop policy if exists "drawings_select_linked_producer" on public.drawings;
create policy "drawings_select_linked_producer"
  on public.drawings for select to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1
      from public.producer_client_links l
      where l.producer_user_id = auth.uid()
        and l.status = 'active'
        and l.share_fields
        and l.client_id::text = coalesce(properties->>'cliente_id', '')
    )
  );

drop policy if exists "relatorios_v2_select_linked_producer" on public.relatorios_v2;
create policy "relatorios_v2_select_linked_producer"
  on public.relatorios_v2 for select to authenticated
  using (
    deleted_at is null
    and exists (
      select 1
      from public.producer_client_links l
      where l.client_id = relatorios_v2.client_id
        and l.producer_user_id = auth.uid()
        and l.status = 'active'
        and l.share_reports
    )
  );

notify pgrst, 'reload schema';
