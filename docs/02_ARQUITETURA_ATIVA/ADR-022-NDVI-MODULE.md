# ADR 022: Módulo NDVI Restruturado com DIP e Migration V27

## Contexto
O módulo NDVI existia mas com dependências restritivas e forte acoplamento (lendo geometrias diretamente de `consultoria_module` via repository no provider). Precisávamos que o contrato expusesse de forma transparente o uso offline + dependências mais robustas sem corromper a modularidade.

## Decisão
1. Adicionado o contrato Dependency Inversion Principle `IFieldLookup` em `core/contracts/`.
2. O cache SQLite foi dropado e reconstruído via V27 para um esquema idempotente onde a entidade realoca a dependência isoladamente.
3. Repositório simplificado — datasource remoto mantém chamadas em `bbox` como detalhe de payload interno, não como exposição de interface.
4. `NdviPanelWidget` removido temporariamente em favorecimento do `NdviTalhaoSheet` na próxima release (Fase 2a).

## Consequências
- A compilação é restaurada momentaneamente com um placeholder do PanelWidget.
- Zero dependência inter-módulos `ndvi` importando `consultoria`.

---

## Estado atual (Dez/2026)

- `IFieldLookup` está em `lib/core/contracts/i_field_lookup.dart:63`. `ndvi/` não importa `consultoria/` nem `drawing/` (`rg` nesses imports em `lib/modules/ndvi` vazio).
- A composição vigente é `ChainedFieldLookup` em `lib/main.dart:370-376` (ADR-042): drawing primeiro, fallback geofence/consultoria.
- `NdviTalhaoSheet` existe (`lib/modules/ndvi/presentation/widgets/ndvi_talhao_sheet.dart:17`). `NdviPanelWidget` não existe em `lib/`.
- Schema SQLite vigente: v65 (`lib/core/database/database_helper.dart:29`). V27 recriou `ndvi_cache` (`database_migrations_v24_v38.dart:171-201`). `spectral_index` entra em `migrateToV65` (`database_migrations_v65.dart:13`, coluna em `:51`, ADR-082).
