import 'ndvi_latest_summary.dart';
import 'ndvi_spectral_index.dart';

/// Lookup neutro da imagem NDVI por talhão. ADR-045.
///
/// Sem [imageDate], devolve a última imagem renderizável.
/// Com [imageDate] (`yyyy-MM-dd`), materializa essa data pelo mesmo
/// `ensureImageForDate` do histórico. O DTO [NdviLatestSummary] não muda.
/// Com [onOrBefore], devolve a imagem mais nova até esse dia (horário local),
/// ou nulo. Nunca devolve uma imagem posterior.
abstract interface class INdviLatestLookup {
  Future<NdviLatestSummary?> getLatest(
    String fieldId, {
    String? imageDate,
    DateTime? onOrBefore,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  });
}
