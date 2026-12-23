import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';

/// Id SQLite/local: legado NDVI sem sufixo; NDRE/NDMI com `_ndre` / `_ndmi`.
String ndviImageStorageId(
  String fieldId,
  String dateKey,
  NdviSpectralIndex index,
) {
  if (index == NdviSpectralIndex.ndvi) return '${fieldId}_$dateKey';
  return '${fieldId}_${dateKey}_${index.wire}';
}

NdviSpectralIndex ndviSpectralIndexFromStorageId(String id) {
  if (id.endsWith('_ndre')) return NdviSpectralIndex.ndre;
  if (id.endsWith('_ndmi')) return NdviSpectralIndex.ndmi;
  return NdviSpectralIndex.ndvi;
}

bool ndviImageMatchesSpectralIndex(
  String imageId,
  NdviSpectralIndex index,
) {
  return ndviSpectralIndexFromStorageId(imageId) == index;
}