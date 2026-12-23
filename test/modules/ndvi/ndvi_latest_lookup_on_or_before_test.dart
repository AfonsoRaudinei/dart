import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/infra/ndvi_latest_lookup_adapter.dart';

import 'fake_ndvi_repository.dart';

NdviImage _image(
  DateTime date, {
  bool downloaded = true,
  String source = 'sentinel',
  double mean = 0.5,
}) => NdviImage(
  id: 'f1_${ndviImageDateKey(date)}',
  fieldId: 'f1',
  imageDate: date,
  ndviMin: mean,
  ndviMax: mean,
  ndviMean: mean,
  source: source,
  fetchedAt: DateTime(2026, 11),
  syncStatus: 0,
  imageUrl: downloaded ? 'https://example.com/ndvi.png' : null,
);

/// Datas em [downloadable] existem no servidor; as outras lançam (sem rede).
class _Repository extends FakeNdviRepository {
  final Set<String> downloadable = {};
  final List<String> ensured = [];

  @override
  Future<NdviImage?> ensureImageForDate(
    String fieldId,
    String imageDate, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    ensured.add(imageDate);
    if (!downloadable.contains(imageDate)) throw StateError('sem rede');
    return _image(DateTime.parse(imageDate));
  }
}

void main() {
  late _Repository repo;

  setUp(() => repo = _Repository());

  Future<DateTime?> dateFor(DateTime visit) async =>
      (await NdviLatestLookupAdapter(
        repo,
      ).getLatest('f1', onOrBefore: visit))?.imageDate;

  test('ignora imagem posterior à visita e aceita a do mesmo dia', () async {
    await repo.save(_image(DateTime(2026, 10, 28)));
    await repo.save(_image(DateTime(2026, 10, 16)));
    await repo.save(_image(DateTime(2026, 10, 10)));

    expect(await dateFor(DateTime(2026, 10, 20)), DateTime(2026, 10, 16));
    expect(await dateFor(DateTime(2026, 10, 16, 8)), DateTime(2026, 10, 16));
  });

  test('visita anterior a todas as imagens fica sem NDVI', () async {
    await repo.save(_image(DateTime(2026, 10, 28)));

    expect(await dateFor(DateTime(2026, 10, 20)), isNull);
    expect(repo.ensured, isEmpty);
  });

  test('baixa a data da visita que ainda não está no aparelho', () async {
    repo.downloadable.add('2026-10-16');
    await repo.save(_image(DateTime(2026, 10, 28)));
    await repo.save(_image(DateTime(2026, 10, 16), downloaded: false));
    await repo.save(_image(DateTime(2026, 10, 10)));

    expect(await dateFor(DateTime(2026, 10, 20)), DateTime(2026, 10, 16));
    expect(repo.ensured, ['2026-10-16']);
  });

  test('sem rede usa a cena anterior já salva', () async {
    await repo.save(_image(DateTime(2026, 10, 16), downloaded: false));
    await repo.save(_image(DateTime(2026, 10, 10)));

    expect(await dateFor(DateTime(2026, 10, 20)), DateTime(2026, 10, 10));
  });

  test('imagem vazia e preview RGB não servem', () async {
    await repo.save(_image(DateTime(2026, 10, 16), mean: 0));
    await repo.save(_image(DateTime(2026, 10, 12), source: 'planet_preview'));
    await repo.save(_image(DateTime(2026, 10, 10)));

    expect(await dateFor(DateTime(2026, 10, 20)), DateTime(2026, 10, 10));
  });
}
