# ADR-083 — Rampas, legenda e stats por índice espectral (NDVI / NDRE / NDMI)

**Status:** ATIVO  
**Data:** Dez/2026

## Contexto

O toolbar do mapa já permite NDVI, NDRE e NDMI (`mapNdviSpectralIndexProvider`). As imagens usavam a mesma rampa RdYlGn do NDVI, inadequada para NDMI (umidade) e pouco calibrada para NDRE em dossel fechado.

## Decisão

1. **NDVI:** rampa e limiares atuais inalterados (incl. Ouro refinado).
2. **NDRE:** mantém vermelho→verde (ruim→bom) com limiares `<0`, `<0,2`, `<0,4`, `<0,6`. Stats UINT8 normalizados em `0…0,65`, faixa típica em dossel fechado (~0,15–0,55) conforme literatura red-edge/clorofila (Barnes et al., 2000; Clevers & Gitelson).
3. **NDMI:** rampa marrom (seco) → azul-esverdeado (úmido), limiares `-0,15`, `0`, `0,15`, `0,30`. Base conceitual: índice de umidade da vegetação (Gao, 1996, *Int. J. Remote Sens.*).
4. **App:** `ndvi_spectral_colormap.dart` é fonte das classes; `MapNdviColorLegend` observa o índice ativo; dimensão na legenda: Vigor / Vigor — dossel fechado / Umidade da planta.
5. **Stats locais a partir do PNG:** `computeSpectralStatsFromColormapPngFile` usa buckets por índice; rótulo do percentual das duas piores classes: `% vigor baixo` (NDVI/NDRE) vs `% estresse hídrico` (NDMI).

## Consequências

- `test/supabase/ndvi_fetch_contract_test.dart` valida cores NDVI/NDRE/NDMI nos evalscripts.
- Deploy da Edge Function `ndvi-fetch` necessário para rampas novas no servidor.