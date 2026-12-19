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
   `avaliacoes_json`: `[{"url": "...", "legenda": "..."}]`. A chave só é
   gravada quando há fotos extras.
3. Leitores usam `AvaliacaoItem.fotos` (todas, na ordem). Vale para pin, story,
   sheet do case e edição. O relatório HTML lê a mesma chave.
4. Não há teto de fotos. Extra sem URL não é gravada.
5. Foto com legenda vazia sai no relatório como "Foto N". Nome ausente (case
   antigo) mantém "Lado A/B/C".

## Compatibilidade

- Sem migration: `avaliacoes_json` já é TEXT com JSON. SQLite não muda.
- Cases antigos não têm a chave e seguem iguais.
- App antigo mostra só as 3 primeiras fotos. **Se ele editar e salvar o case, as
  extras se perdem**, porque ele não conhece a chave.

## Limitações

- O story continua mostrando só as 2 primeiras fotos.
- Muitas fotos deixam o relatório exportado mais pesado.
