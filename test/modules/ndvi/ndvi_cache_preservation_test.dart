import 'dart:async';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/ndvi_repository_impl.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_providers.dart';

class _Local implements NdviLocalDatasource {
  final Map<String, NdviImageModel> rows = {};

  void seed(NdviImageModel model) => rows[model.imageDate] = model;

  @override
  Future<List<NdviImageModel>> getAll(
    String fieldId, {
    NdviSpectralIndex? spectralIndex,
  }) async =>
      rows.values
          .where(
            (m) => spectralIndex == null || m.spectralIndex == spectralIndex,
          )
          .toList()
        ..sort((a, b) => b.imageDate.compareTo(a.imageDate));

  @override
  Future<NdviImageModel?> getByFieldIdAndDate(
    String fieldId,
    String imageDate, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async => rows[imageDate];

  @override
  Future<void> save(NdviImage image) async =>
      seed(NdviImageModel.fromEntity(image));

  @override
  Future<void> replaceAll(String fieldId, List<NdviImage> images) async {
    rows.clear();
    for (final image in images) {
      await save(image);
    }
  }

  @override
  Future<void> replaceSpectralIndexRows(
    String fieldId,
    NdviSpectralIndex spectralIndex,
    List<NdviImage> images,
  ) async {
    rows.removeWhere(
      (_, m) => m.fieldId == fieldId && m.spectralIndex == spectralIndex,
    );
    for (final image in images) {
      await save(image);
    }
  }

  @override
  Future<void> deleteAll(String fieldId) async => rows.clear();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Remote implements NdviRemoteDatasource {
  NdviRemoteFetchResult? result;
  bool offline = false;
  Completer<void>? gate;
  int calls = 0;
  Set<String>? kept;

  @override
  Future<NdviRemoteFetchResult?> fetchNdvi({
    required String fieldId,
    List<double>? bbox,
    String? geometry,
    String? date,
    String source = 'auto',
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    calls++;
    await gate?.future;
    if (offline) throw Exception('sem rede');
    return result;
  }

  @override
  Future<void> prunePngsForField(
    String fieldId, {
    required Set<String> keepPaths,
  }) async => kept = keepPaths;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Lookup implements IFieldLookup {
  FieldSummary summary = _field;

  @override
  Future<FieldSummary?> findById(String fieldId) async => summary;

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];

  @override
  Future<List<FieldSummary>> listAll() async => const [];
}

const _field = FieldSummary(
  id: 'F1',
  name: 'Talhão',
  farmId: 'FAZ1',
  bbox: [-50.0, -20.0, -49.0, -19.0],
);

NdviImageModel _scene(String date, {String? path, String source = 'sentinel'}) =>
    NdviImageModel(
      id: 'F1_$date',
      fieldId: 'F1',
      imageDate: date,
      ndviMin: 0.1,
      ndviMax: 0.8,
      ndviMean: 0.5,
      source: source,
      fetchedAt: '2026-12-01T00:00:00',
      syncStatus: 0,
      localPath: path,
    );

void main() {
  late _Local local;
  late _Remote remote;
  late _Lookup lookup;
  late InMemoryNdviCachePolicy policy;
  late NdviRepositoryImpl repo;
  late Set<String> stale;
  bool? refined;

  List<String> days(List<NdviImage> images) =>
      images.map((image) => ndviImageDateKey(image.imageDate)).toList();

  setUp(() {
    local = _Local();
    remote = _Remote();
    lookup = _Lookup();
    policy = InMemoryNdviCachePolicy();
    stale = {};
    refined = false;
    repo = NdviRepositoryImpl(
      local,
      remote,
      lookup,
      cachePolicy: policy,
      isRefinedEnabled: () => refined,
      onStaleChanged: (id, value) => value ? stale.add(id) : stale.remove(id),
    );
  });

  Future<void> seedSynced({Duration age = Duration.zero, bool? tier}) async {
    local
      ..seed(_scene('2026-12-01', path: '/tmp/a.png'))
      ..seed(_scene('2026-11-20', path: '/tmp/b.png'));
    await policy.markSynced(
      'F1',
      ndviOriginFingerprintWithTier(_field, tier ?? false),
    );
    policy.syncedAt['F1|ndvi'] = DateTime.now().subtract(age);
  }

  const expired = Duration(hours: 25);

  group('cache vencido', () {
    test('sem rede mantém e devolve as imagens salvas', () async {
      await seedSynced(age: expired);
      remote.offline = true;

      expect(days(await repo.getByFieldId('F1')), ['2026-12-01', '2026-11-20']);
      expect(local.rows, hasLength(2));
      expect(stale, {'F1'});

      final latest = await repo.getLatestByFieldId('F1');
      expect(latest?.localPath, '/tmp/a.png');
    });

    test('falha passageira não grava nada e tenta de novo depois', () async {
      await seedSynced(age: expired);
      remote.result = const NdviRemoteFetchResult(
        degradedReason: 'cdse_process_failed',
      );
      expect(await repo.getByFieldId('F1'), hasLength(2));
      expect(stale, {'F1'});

      remote.result = NdviRemoteFetchResult(
        image: _scene('2026-12-15', path: '/tmp/c.png'),
        availableDates: const ['2026-12-15', '2026-12-10'],
      );
      // Cena já baixada fica mesmo fora do índice; a data nova entra.
      expect(days(await repo.getByFieldId('F1')), [
        '2026-12-15',
        '2026-12-10',
        '2026-12-01',
        '2026-11-20',
      ]);
      expect(stale, isEmpty);
      expect(remote.kept, {'/tmp/a.png', '/tmp/b.png', '/tmp/c.png'});
    });

    test('sem cena nova no período mantém as salvas por mais um TTL', () async {
      await seedSynced(age: expired);
      remote.result = const NdviRemoteFetchResult(
        degradedReason: 'cdse_no_scenes',
      );
      expect(await repo.getByFieldId('F1'), hasLength(2));
      await repo.getByFieldId('F1');
      expect(remote.calls, 1);
      expect(stale, isEmpty);
    });

    test('imagem vazia salva volta a ser data para baixar', () async {
      await seedSynced(age: expired);
      local.seed(
        const NdviImageModel(
          id: 'F1_2026-11-20',
          fieldId: 'F1',
          imageDate: '2026-11-20',
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'sentinel_refined',
          fetchedAt: '2026-11-21T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/vazia.png',
        ),
      );
      remote.result = NdviRemoteFetchResult(
        image: _scene('2026-12-15', path: '/tmp/c.png'),
        availableDates: const ['2026-12-15', '2026-11-20'],
      );
      final images = await repo.getByFieldId('F1');
      expect(days(images), ['2026-12-15', '2026-12-01', '2026-11-20']);
      expect(images.last.localPath, isNull);
      expect(images[1].localPath, '/tmp/a.png');
    });

    test('preview RGB não substitui NDVI já baixado no mesmo dia', () async {
      await seedSynced(age: expired);
      remote.result = NdviRemoteFetchResult(
        image: _scene(
          '2026-12-01',
          path: '/tmp/planet.png',
          source: 'planet_preview',
        ),
        availableDates: const ['2026-12-01'],
      );
      final images = await repo.getByFieldId('F1');
      expect(images.first.localPath, '/tmp/a.png');
    });
  });

  test('geometria nova sem rede não mostra o recorte antigo', () async {
    await seedSynced();
    lookup.summary = const FieldSummary(
      id: 'F1',
      name: 'Talhão',
      farmId: 'FAZ1',
      bbox: [-51.0, -21.0, -48.0, -18.0],
    );
    remote.offline = true;

    await expectLater(repo.getByFieldId('F1'), throwsException);
    expect(local.rows, hasLength(2));
  });

  test('sem cache, falha passageira não vira data de hoje gravada', () async {
    remote.result = const NdviRemoteFetchResult(
      degradedReason: 'cdse_oauth_failed',
    );
    final images = await repo.getByFieldId('F1');
    expect(images.single.source, 'unavailable');
    expect(local.rows, isEmpty);

    await repo.getByFieldId('F1');
    expect(remote.calls, 2);
  });

  test('falha passageira gravada por versão antiga não trava o talhão', () async {
    local.seed(
      const NdviImageModel(
        id: 'F1_2026-12-18',
        fieldId: 'F1',
        imageDate: '2026-12-18',
        ndviMin: 0,
        ndviMax: 0,
        ndviMean: 0,
        source: 'unavailable',
        fetchedAt: '2026-12-18T00:00:00',
        syncStatus: 0,
        sentinelDegradedReason: 'cdse_process_failed',
      ),
    );
    await policy.markSynced('F1', ndviOriginFingerprintWithTier(_field, false));
    remote.result = NdviRemoteFetchResult(
      image: _scene('2026-12-15', path: '/tmp/c.png'),
    );
    expect(days(await repo.getByFieldId('F1')), ['2026-12-15']);
  });

  test('data que falhou volta à rede no próximo pedido', () async {
    local.seed(_scene('2026-12-10'));
    remote.result = const NdviRemoteFetchResult(
      degradedReason: 'cdse_process_failed',
    );
    final failed = await repo.ensureImageForDate('F1', '2026-12-10');
    expect(failed?.source, 'unavailable');
    expect(local.rows['2026-12-10']?.source, 'sentinel');

    remote.result = NdviRemoteFetchResult(
      image: _scene('2026-12-10', path: '/tmp/c.png'),
    );
    final ok = await repo.ensureImageForDate('F1', '2026-12-10');
    expect(ok?.localPath, '/tmp/c.png');
    expect(remote.calls, 2);
  });

  group('plano', () {
    test('ainda carregando não invalida cache Ouro', () async {
      await seedSynced(tier: true);
      refined = null;
      remote.offline = true;

      expect(await repo.getByFieldId('F1'), hasLength(2));
      expect(remote.calls, 0);
    });

    test('sincronizar com plano nulo preserva o tier gravado', () async {
      await seedSynced(age: expired, tier: true);
      refined = null;
      remote.result = NdviRemoteFetchResult(
        image: _scene('2026-12-15', path: '/tmp/c.png'),
      );
      await repo.getByFieldId('F1');
      expect(policy.fingerprints['F1|ndvi'], endsWith('|refined_v2'));
    });

    test('upgrade real para Ouro troca as imagens', () async {
      await seedSynced();
      refined = true;
      remote.result = NdviRemoteFetchResult(
        image: _scene(
          '2026-12-15',
          path: '/tmp/ouro.png',
          source: 'sentinel_refined',
        ),
        availableDates: const ['2026-12-15', '2026-12-01'],
      );
      final images = await repo.getByFieldId('F1');
      expect(days(images), ['2026-12-15', '2026-12-01']);
      expect(images.last.localPath, isNull);
    });
  });

  group('recarregar', () {
    test('sem rede não apaga nada', () async {
      await seedSynced();
      remote.offline = true;
      await repo.refreshByFieldId('F1');
      expect(local.rows, hasLength(2));
      expect(stale, {'F1'});
      expect(await repo.getByFieldId('F1'), hasLength(2));
    });

    test('com rede troca tudo, inclusive imagem ruim salva', () async {
      await seedSynced();
      remote.result = NdviRemoteFetchResult(
        image: _scene('2026-12-01', path: '/tmp/nova.png'),
        availableDates: const ['2026-12-01'],
      );
      await repo.refreshByFieldId('F1');
      expect(local.rows.values.single.localPath, '/tmp/nova.png');
      expect(remote.kept, {'/tmp/nova.png'});
    });
  });

  test('mapa e chips ao mesmo tempo fazem um só download', () async {
    remote.result = NdviRemoteFetchResult(
      image: _scene('2026-12-15', path: '/tmp/c.png'),
    );
    await Future.wait([
      repo.getLatestByFieldId('F1'),
      repo.getByFieldId('F1'),
    ]);
    expect(remote.calls, 1);
  });

  test('falha passageira na data não entra em laço de rede', () async {
    local.seed(_scene('2026-12-10'));
    await policy.markSynced('F1', ndviOriginFingerprintWithTier(_field, false));
    remote.result = const NdviRemoteFetchResult(
      degradedReason: 'cdse_process_failed',
    );
    final container = ProviderContainer(
      overrides: [ndviRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.listen(ndviEnsureCurrentDateProvider('F1'), (_, __) {});

    final image = await container.read(
      ndviEnsureCurrentDateProvider('F1').future,
    );
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(image?.sentinelDegradedReason, 'cdse_process_failed');
    expect(remote.calls, 1);
  });
}
