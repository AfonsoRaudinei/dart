# ADR-045 — Contratos NDVI e visita ativa (Fase 2)

**Status:** ATIVO  
**Data:** Jun/2026

## Decisão

- `IVisitClientLookup.getClientHierarchy()` — DTO `VisitClientHierarchy` para map/visit card
- `INdviFieldPresenter` — abre sheet NDVI sem import de `ndvi/`
- `INdviLatestLookup` + `NdviLatestSummary` — preview em consultoria sem import de `ndvi/`

`NdviLatestSummary` também carrega o caminho local e a URL da última imagem (`localPath` e `imageUrl`, opcionais) para o preview do card de talhão na ficha do cliente. A consultoria lê esses campos pelo contrato e não importa `modules/ndvi/`.

`source` e `isColormap` distinguem o raster Sentinel do preview RGB Planet. Só `isColormap` autoriza o card a georreferenciar a imagem no bbox do talhão. O adapter preenche `isColormap` com `ndviIsColormapSource`.

`INdviLatestLookup.getLatest` aceita `onOrBefore` (Dez/2026): devolve a imagem NDVI mais nova até aquele dia, ou nulo. O relatório de visita usa esse parâmetro (ADR-054).

## Implementadores

| Contrato | Módulo |
|---|---|
| `getClientHierarchy` | `consultoria/clients/infra/visit_client_lookup_adapter.dart` |
| `INdviFieldPresenter` | `ndvi/infra/ndvi_field_presenter_adapter.dart` |
| `INdviLatestLookup` | `ndvi/infra/ndvi_latest_lookup_adapter.dart` |

## Consumidores migrados

- `map/presentation/widgets/visit_active_card.dart`
- `consultoria/clients/presentation/screens/field_detail_screen.dart`
