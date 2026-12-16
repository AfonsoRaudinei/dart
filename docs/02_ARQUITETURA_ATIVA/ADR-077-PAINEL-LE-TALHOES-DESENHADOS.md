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

- Ocorrência nova passa a gravar `field_id` quando o pino cai num desenho do
  cliente escolhido; sem nenhum, num talhão sem dono conhecido. O de outro
  cliente nunca entra. Sem cliente escolhido, só vincula se o ponto não for
  disputado por dois donos. Vale o de menor área (`smallestFieldAt`), como no
  Painel.
- Ocorrências antigas continuam sem `field_id` no banco até serem editadas.
