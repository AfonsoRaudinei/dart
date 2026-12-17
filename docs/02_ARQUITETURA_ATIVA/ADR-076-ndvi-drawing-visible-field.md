# ADR-076 — NDVI e id visível do talhão (drawing)

**Status:** Aceito  
**Data:** Dez/2026

## Contexto

A deduplicação de geometrias no módulo drawing (PR #842) pode deixar talhões inativos no servidor com um gêmeo ativo de mesma geometria. Cache NDVI e overlay do mapa usam `field_id` do desenho; um id obsoleto deixa de ter vértices ativos e o NDVI some na tela mesmo com dados locais.

## Decisão

1. A chave de colapso por geometria inclui `nome` normalizado — polígonos com mesmo shape e nomes diferentes não colapsam.
2. Contratos em `core/contracts/`:
   - `IDrawingVisibleFieldResolver` — mapeia id inativo/stale → id do feature ativo equivalente.
   - `INdviFieldCacheRetarget` — move linhas SQLite NDVI de `from_field_id` para `to_field_id` preservando PK `id` (`{fieldId}_{dateKey}`).
3. Map NDVI overlay e camadas UI resolvem o id antes de buscar raster e retargetam cache quando o id muda.

## Consequências

- drawing implementa resolver; ndvi implementa retarget; `ui/` e `core/state/map_ndvi_overlay.dart` consomem só contratos.
- Sem schema SQLite novo.