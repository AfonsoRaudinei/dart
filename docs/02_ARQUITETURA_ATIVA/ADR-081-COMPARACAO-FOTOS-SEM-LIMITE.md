# ADR-081 — Avaliação: fotos sem limite por comparação

**Data:** 19/12/2026
**Status:** PROPOSTO (passa a APROVADO com o merge do PR)
**Módulos:** `marketing/`, `core/html_templates/` (renderer de marketing)

## Contexto

Cada comparação guardava até 3 fotos, em campos fixos (A, B e C). O consultor
quer usar a Avaliação para acompanhar vários momentos da lavoura.

## Decisão

1. As 3 primeiras fotos continuam em `foto_lado_{a,b,c}_path` e
   `nome_lado_{a,b,c}`.
2. Da 4ª em diante vão para `fotos_extras`, dentro do próprio item de
   `avaliacoes_json`: `[{"url": "...", "legenda": "..."}]`. A chave é
   sempre gravada, mesmo vazia.
3. Leitores usam `AvaliacaoItem.fotos` (todas, na ordem). Vale para pin, story,
   sheet do case e edição. O relatório HTML lê a mesma chave.
4. Não há teto de fotos. Extra sem URL não é gravada.
5. Foto com legenda vazia sai no relatório como "Foto N". Nome ausente (case
   antigo) mantém "Lado A/B/C".

## Compatibilidade

- Sem coluna nova: `avaliacoes_json` já é TEXT com JSON. SQLite não muda.
- Cases antigos não têm a chave e seguem iguais.
- App antigo mostra só as 3 primeiras fotos e, ao salvar, regrava o JSON sem
  `fotos_extras`. O gatilho `trg_marketing_cases_preserva_fotos_extras` repõe as
  extras da comparação de mesmo `id`. Chave presente e vazia é remoção de
  propósito e passa direto.
- **Pré-requisito de release:** aplicar
  `supabase/migrations/20261219180000_marketing_cases_preserva_fotos_extras.sql`
  antes de publicar a versão do app. Sem ela o app funciona, mas sem a proteção.
- A política de versão (ADR-072) não resolve sozinha: compara só
  `major.minor.patch`, e duas builds da mesma versão são iguais para ela.

## Limitações

- Se a foto do pin for uma extra e um app antigo salvar o case, a foto volta, mas
  a escolha do pin cai na padrão.
- O story continua mostrando só as 2 primeiras fotos.
- Muitas fotos deixam o relatório exportado mais pesado.
