# ADR-077 — O Painel lê os talhões desenhados

**Status:** Aceito · Dez/2026

## Contexto

`FieldLookupAdapter.listAll()` devolvia lista vazia e a tabela `fields` não recebe os
desenhos. O Painel mostrava zero talhões e a ocorrência não descobria o talhão pelo pino.

## Decisão

1. `IFieldLookup.listAll()` do `drawing/` devolve os desenhos ativos, sem os de teste.
2. `FieldSummary.clientId` (opcional): o desenho pode ter cliente sem ter fazenda válida.
3. `OccurrenceSummary.withFieldId()`: cópia para leitura derivada.
4. A geometria "ponto no talhão" passa para `core/domain/point_in_field_geometry.dart`.
5. O Painel liga ocorrência sem `fieldId` ao menor talhão do cliente que contém o pino,
   só em memória. Não há backfill nem schema novo.

## Consequências

- Ocorrência nova com pino dentro de um desenho passa a gravar `field_id`.
- Ocorrências antigas continuam sem `field_id` no banco e nas demais telas.
