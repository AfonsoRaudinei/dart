# ADR-069 — Leitura do cadastro vinculado só com campos de contato

**Status:** fase 1 aplicada em 29/11/2026 (`20261130012704`, projeto `pyoejhhkjlrjijiviryq`). Fase 2 pendente: o acesso à linha inteira continua aberto.  
**Data:** 29/11/2026  
**Bounded context:** `produtor/` (leitura) · Supabase

## Problema

`clients_select_linked_producer` libera a linha inteira de `public.clients` a
quem tem vínculo ativo, seja produtor ou outro consultor. A linha leva dados
internos do consultor: `observacoes` e `perfil_*` (perfil de atendimento). O
app não mostra esses campos, mas os baixava com `select()`. RLS filtra linhas,
não colunas.

## Decisão

1. **Fase 1:** função `get_linked_client(uuid)`, `security definer`, devolve
   `id`, nome, telefone, e-mail, cidade e UF, só para vínculo ativo do usuário
   autenticado. O app usa a função. Se ela ainda não existir (`PGRST202`),
   pede as mesmas colunas direto na tabela, nunca `select()` sem lista.
2. **Fase 2:** remover `clients_select_linked_producer`. Só ela fecha o acesso.
   O script fica em `supabase/pending/` até a versão nova estar instalada.

## Consequências

- Entre as fases, um cliente modificado ou uma versão antiga ainda consegue ler
  as colunas internas.
- Depois da fase 2, versões antigas deixam de ver o vínculo até atualizar.
- O consultor não muda: lê os próprios clientes por `clients_select_own`.
- Campo novo que o produtor precise ver entra na função por migration.

## Alternativa descartada

Mover os campos internos para outra tabela fecharia o acesso de imediato, mas
o consultor com versão antiga grava e relê esses campos em `clients`, e
perderia observações e perfil na sincronização.
