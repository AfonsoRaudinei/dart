import '../../../core/contracts/i_ndvi_series_lookup.dart';
import '../../../core/contracts/ndvi_spectral_index.dart';
import '../data/datasources/ndvi_local_datasource.dart';
import '../domain/ndvi_image_utils.dart';

/// Histórico NDVI do cache local (`ndvi_cache`). ADR-084.
///
/// Só lê o SQLite: não usa o repositório, que pode ir ao satélite.
class NdviSeriesLookupAdapter implements INdviSeriesLookup {
  NdviSeriesLookupAdapter(this._local);

  final NdviLocalDatasource _local;

  @override
  Future<List<NdviPointSummary>> getSeries(
    String fieldId, {
    DateTime? from,
    DateTime? to,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final id = fieldId.trim();
    if (id.isEmpty) return const [];
    final start = from == null ? null : _day(from);
    final end = to == null ? null : _day(to);

    final models = await _local.getAll(id, spectralIndex: spectralIndex);
    final points = <NdviPointSummary>[];
    for (final model in models) {
      if (model.source == 'unavailable') continue;
      // 0/0/0 é amostragem que falhou, não um talhão com NDVI zero.
      if (model.ndviMin == 0 && model.ndviMax == 0 && model.ndviMean == 0) {
        continue;
      }
      if (!model.ndviMean.isFinite) continue;
      final parsed = DateTime.tryParse(model.imageDate);
      if (parsed == null) continue;
      final day = _day(parsed);
      if (start != null && day.isBefore(start)) continue;
      if (end != null && day.isAfter(end)) continue;
      points.add(
        NdviPointSummary(
          imageDate: day,
          ndviMean: model.ndviMean,
          ndviMin: model.ndviMin,
          ndviMax: model.ndviMax,
          source: normalizeNdviSource(model.source),
        ),
      );
    }
    points.sort((a, b) => a.imageDate.compareTo(b.imageDate));
    return points;
  }

  static DateTime _day(DateTime value) {
    final local = value.isUtc ? value.toLocal() : value;
    return DateTime(local.year, local.month, local.day);
  }
}
