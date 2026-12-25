// lib/core/contracts/i_ndvi_series_lookup.dart
//
// Contrato neutro — acessível por todos os bounded contexts.
// ADR-084 (série de evolução do talhão).
//
// PROIBIDO: importar lib/modules/ neste arquivo.

import 'ndvi_spectral_index.dart';

/// Uma imagem do histórico do talhão, só com o que a série usa. ADR-084.
class NdviPointSummary {
  const NdviPointSummary({
    required this.imageDate,
    required this.ndviMean,
    required this.ndviMin,
    required this.ndviMax,
    required this.source,
  });

  final DateTime imageDate;
  final double ndviMean;
  final double ndviMin;
  final double ndviMax;

  /// Fonte persistida (`sentinel`, `planet_preview`, …).
  final String source;
}

/// Histórico NDVI de um talhão lido **só do cache local**. ADR-084.
///
/// Não chama satélite, não baixa imagem e não grava. Data sem imagem no cache
/// fica de fora da lista. Amostra falha (0/0/0) e marcador `unavailable` são
/// descartados. Lista em ordem crescente de data; [from] e [to] contam o dia
/// inteiro, em horário local.
abstract interface class INdviSeriesLookup {
  Future<List<NdviPointSummary>> getSeries(
    String fieldId, {
    DateTime? from,
    DateTime? to,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  });
}
