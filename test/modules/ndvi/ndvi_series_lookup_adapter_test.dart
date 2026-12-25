import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/infra/ndvi_series_lookup_adapter.dart';

/// Cache em memória: o adapter só pode ler daqui (ADR-084).
class _FakeLocal extends NdviLocalDatasource {
  _FakeLocal(this._rows);

  final List<NdviImageModel> _rows;
  final calls = <(String, NdviSpectralIndex?)>[];

  @override
  Future<List<NdviImageModel>> getAll(
    String fieldId, {
    NdviSpectralIndex? spectralIndex,
  }) async {
    calls.add((fieldId, spectralIndex));
    return _rows
        .where(
          (row) =>
              row.fieldId == fieldId &&
              (spectralIndex == null || row.spectralIndex == spectralIndex),
        )
        .toList();
  }
}

NdviImageModel _row(
  String date,
  double mean, {
  String field = 'tal-1',
  String source = 'sentinel',
  double min = 0.1,
  double max = 0.9,
  NdviSpectralIndex index = NdviSpectralIndex.ndvi,
}) {
  return NdviImageModel(
    id: '$field-$date-${index.wire}',
    fieldId: field,
    imageDate: date,
    ndviMin: min,
    ndviMax: max,
    ndviMean: mean,
    source: source,
    fetchedAt: '2026-12-01T00:00:00Z',
    syncStatus: 0,
    spectralIndex: index,
  );
}

void main() {
  group('NdviSeriesLookupAdapter ADR-084', () {
    test('devolve o histórico do cache em ordem crescente', () async {
      final adapter = NdviSeriesLookupAdapter(
        _FakeLocal([
          _row('2026-11-20', 0.71),
          _row('2026-10-15', 0.42),
          _row('2026-11-02', 0.58),
        ]),
      );

      final series = await adapter.getSeries('tal-1');

      expect(series.map((p) => p.imageDate), [
        DateTime(2026, 10, 15),
        DateTime(2026, 11, 2),
        DateTime(2026, 11, 20),
      ]);
      expect(series.map((p) => p.ndviMean), [0.42, 0.58, 0.71]);
      expect(series.first.source, 'sentinel');
    });

    test('descarta amostra 0/0/0 e marcador unavailable', () async {
      final adapter = NdviSeriesLookupAdapter(
        _FakeLocal([
          _row('2026-11-01', 0, min: 0, max: 0),
          _row('2026-11-05', 0.3, source: 'unavailable'),
          _row('2026-11-09', 0.65),
        ]),
      );

      final series = await adapter.getSeries('tal-1');

      expect(series, hasLength(1));
      expect(series.single.imageDate, DateTime(2026, 11, 9));
    });

    test('período conta o dia inteiro nos dois lados', () async {
      final adapter = NdviSeriesLookupAdapter(
        _FakeLocal([
          _row('2026-10-31', 0.4),
          _row('2026-11-01', 0.5),
          _row('2026-11-30', 0.6),
          _row('2026-12-01', 0.7),
        ]),
      );

      final series = await adapter.getSeries(
        'tal-1',
        from: DateTime(2026, 11, 1, 18),
        to: DateTime(2026, 11, 30, 6),
      );

      expect(series.map((p) => p.ndviMean), [0.5, 0.6]);
    });

    test('filtra pelo índice espectral pedido', () async {
      final local = _FakeLocal([
        _row('2026-11-01', 0.5),
        _row('2026-11-01', 0.3, index: NdviSpectralIndex.ndre),
      ]);
      final adapter = NdviSeriesLookupAdapter(local);

      final series = await adapter.getSeries(
        'tal-1',
        spectralIndex: NdviSpectralIndex.ndre,
      );

      expect(series.single.ndviMean, 0.3);
      expect(local.calls.single, ('tal-1', NdviSpectralIndex.ndre));
    });

    test('id vazio não consulta o cache', () async {
      final local = _FakeLocal([_row('2026-11-01', 0.5)]);

      final series = await NdviSeriesLookupAdapter(local).getSeries('  ');

      expect(series, isEmpty);
      expect(local.calls, isEmpty);
    });
  });
}
