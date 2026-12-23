import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';

/// Chave primária em `ndvi_cache` (`field_id` na coluna permanece puro).
String ndviCacheRowId(
  String fieldId,
  String dateKey,
  NdviSpectralIndex index,
) {
  final day = dateKey.length >= 10 ? dateKey.substring(0, 10) : dateKey;
  if (index == NdviSpectralIndex.ndvi) return '${fieldId}_$day';
  return '${fieldId}_${day}_${index.wire}';
}