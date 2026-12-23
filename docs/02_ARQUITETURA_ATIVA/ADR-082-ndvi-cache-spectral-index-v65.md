# ADR-082 — NDVI: spectral_index em ndvi_cache (SQLite v65)

**Status:** Aceito | **Data:** Dez/2026

## Decisão

- Coluna `spectral_index` + `UNIQUE(user_id, field_id, image_date, spectral_index)`.
- Prefs `ndvi_fp_<field>_<wire>` / `ndvi_sync_<field>_<wire>` por índice.
- Prune de PNG: todos os índices persistidos do talhão.
- Downgrade v65→v64: recria ndvi_cache v64; mantém só linhas NDVI (fecha dívida onDowngrade para esta tabela).
