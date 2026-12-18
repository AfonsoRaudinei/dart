/// Baixa o NDVI do talhão de novo e troca o cache local. Sem rede, as imagens
/// salvas ficam. ADR-045, ADR-080.
abstract interface class INdviFieldRefresh {
  Future<void> clearCacheAndReload(String fieldId);
}
