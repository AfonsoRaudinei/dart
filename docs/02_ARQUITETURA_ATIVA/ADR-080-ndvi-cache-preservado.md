# ADR-080 — NDVI: cache preservado em falha

**Status:** Aceito  
**Data:** Dez/2026

## Contexto

O cache NDVI era apagado antes do download. Com o TTL de 24h vencido e sem rede, o talhão perdia todas as imagens. Uma falha passageira do Sentinel era gravada como `unavailable` e bloqueava novas tentativas até o próximo TTL. O plano ainda carregando contava como troca de plano e também apagava o cache Ouro.

## Decisão

Altera os itens 2 e 5 dos invariantes da ADR-042 e complementa a ADR-060.

1. O índice só é trocado depois do download, em uma transação (`NdviLocalDatasource.replaceAll`).
2. `NdviCachePolicy.check` devolve o motivo:
   - `expired` e `tierChanged`: sem download, as imagens salvas continuam na tela, com aviso.
   - `originChanged`: a imagem tem outro recorte. Nada é apagado, mas o erro propaga.
3. No `expired`, cenas já baixadas são mantidas. Em `tierChanged`, `originChanged` e "Recarregar", tudo é trocado.
4. Só respostas definitivas do catálogo (`requested_date_unavailable`, `*_no_scenes`) são gravadas. Outros motivos aparecem na tela e a próxima tentativa volta à rede.
5. `INdviRefinedEntitlement.isNdviRefinedEnabled` é nulo enquanto o plano não foi resolvido. Nulo não muda o tier do cache.
6. Cada download grava um PNG com nome próprio. A limpeza remove PNGs e máscaras sem linha no cache, com folga de 5 minutos para downloads em curso.

## Consequências

- Sem schema SQLite novo e sem mudança na Edge Function.
- O histórico local pode passar dos 90 dias da janela da Edge Function.
- Pedidos simultâneos do mesmo talhão dividem um só download do índice.
