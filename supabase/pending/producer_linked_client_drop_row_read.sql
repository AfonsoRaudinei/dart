-- ADR-069, fase 2: fecha a leitura da linha inteira de `clients` pelo produtor.
--
-- NÃO está em `migrations/` de propósito: `supabase db push` não aplica.
--
-- Antes de aplicar:
--   1. a fase 1 (`get_linked_client`) está no servidor;
--   2. a versão do app que usa a função está instalada nos aparelhos.
--
-- Efeito em app anterior: a consulta volta vazia, sem erro, e o produtor
-- deixa de ver o vínculo inteiro (inclusive fazendas e talhões) até
-- atualizar.
--
-- Para aplicar: mover para `migrations/` com um carimbo de data novo.

drop policy if exists "clients_select_linked_producer" on public.clients;

notify pgrst, 'reload schema';
