import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';

abstract class INdviRepository {
  Future<List<NdviImage>> getByFieldId(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  });
  Future<NdviImage?> getLatestByFieldId(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  });
  Future<NdviImage?> ensureImageForDate(
    String fieldId,
    String imageDate, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  });
  Future<void> save(NdviImage image);

  /// Baixa tudo de novo. O cache com imagem só é trocado se o download chegar.
  Future<void> refreshByFieldId(String fieldId);

  /// Copia o índice NDVI local de um id de talhão substituído no mapa.
  Future<void> retargetFieldCache(String fromFieldId, String toFieldId);
}
