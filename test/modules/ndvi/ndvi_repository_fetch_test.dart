import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/ndvi_repository_impl.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';

class FakeLocalDataSource implements NdviLocalDatasource {
  @override
  Future<void> replaceAll(String fieldId, List<NdviImage> images) async {
    await deleteAll(fieldId);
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
    nextList = const [];
    _saved.removeWhere(
      (_, m) => m.fieldId == fieldId && m.spectralIndex == spectralIndex,
    );
    for (final image in images) {
      await save(image);
    }
  }

  NdviImageModel? lastSaved;
  NdviImageModel? nextReturn;
  List<NdviImageModel> nextList = const [];
  final Map<String, NdviImageModel> _saved = {};

  @override
  Future<NdviImageModel?> getLatest(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async =>
      nextReturn;

  @override
  Future<NdviImageModel?> getByFieldIdAndDate(
    String fieldId,
    String imageDate, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    return _saved['$fieldId|$imageDate|${spectralIndex.wire}'];
  }

  @override
  Future<List<NdviImageModel>> getAll(
    String fieldId, {
    NdviSpectralIndex? spectralIndex,
  }) async {
    if (nextList.isNotEmpty) return nextList;
    return _saved.values
        .where(
          (m) =>
              m.fieldId == fieldId &&
              (spectralIndex == null || m.spectralIndex == spectralIndex),
        )
        .toList()
      ..sort((a, b) => b.imageDate.compareTo(a.imageDate));
  }

  @override
  Future<void> save(NdviImage image) async {
    final model = NdviImageModel.fromEntity(image);
    lastSaved = model;
    _saved['${model.fieldId}|${model.imageDate}|${model.spectralIndex.wire}'] =
        model;
  }

  void seed(NdviImageModel model) {
    lastSaved = model;
    _saved['${model.fieldId}|${model.imageDate}|${model.spectralIndex.wire}'] =
        model;
  }

  @override
  Future<void> deleteAll(String fieldId) async {
    _saved.removeWhere((_, model) => model.fieldId == fieldId);
    nextList = const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeRemoteDataSource implements NdviRemoteDatasource {
  NdviImageModel? nextReturn;
  NdviImageModel? nextSentinelReturn;
  NdviRemoteFetchResult? nextResult;
  bool called = false;
  bool throwOnFetch = false;
  int fetchCount = 0;
  String? lastDate;
  String? lastSource;

  @override
  Future<NdviRemoteFetchResult?> fetchNdvi({
    required String fieldId,
    List<double>? bbox,
    String? geometry,
    String? date,
    String source = 'auto',
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    called = true;
    fetchCount++;
    lastBbox = bbox;
    lastGeometry = geometry;
    lastDate = date;
    lastSource = source;
    if (throwOnFetch) throw Exception('remote unavailable');
    if (source == 'sentinel' && nextSentinelReturn != null) {
      return NdviRemoteFetchResult(image: nextSentinelReturn);
    }
    if (nextResult != null) return nextResult;
    if (nextReturn != null) {
      return NdviRemoteFetchResult(image: nextReturn);
    }
    return null;
  }

  List<double>? lastBbox;
  String? lastGeometry;

  @override
  Future<void> prunePngsForField(
    String fieldId, {
    required Set<String> keepPaths,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeFieldLookup implements IFieldLookup {
  FieldSummary? nextReturn;

  @override
  Future<FieldSummary?> findById(String fieldId) async => nextReturn;

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => [];

  @override
  Future<List<FieldSummary>> listAll() async => [];
}

void main() {
  late NdviRepositoryImpl repository;
  late FakeLocalDataSource local;
  late FakeRemoteDataSource remote;
  late FakeFieldLookup lookup;

  setUp(() {
    local = FakeLocalDataSource();
    remote = FakeRemoteDataSource();
    lookup = FakeFieldLookup();
    repository = NdviRepositoryImpl(local, remote, lookup);
  });

  test(
    'Cenário 1: cache vazio + bbox disponível → chama remote e salva',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      remote.nextReturn = const NdviImageModel(
        id: 'IMG1',
        fieldId: fieldId,
        imageDate: '2026-01-01',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-01-01',
        syncStatus: 0,
      );

      final result = await repository.getLatestByFieldId(fieldId);

      expect(result, isNotNull);
      expect(remote.called, isTrue);
      expect(local.lastSaved?.id, 'IMG1');
    },
  );

  test(
    'getByFieldId: cache vazio + bbox disponível → chama remote, salva e retorna lista',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      remote.nextReturn = const NdviImageModel(
        id: 'IMG1',
        fieldId: fieldId,
        imageDate: '2026-01-01',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-01-01',
        syncStatus: 0,
      );

      final result = await repository.getByFieldId(fieldId);

      expect(result, hasLength(1));
      expect(result.single.id, 'IMG1');
      expect(remote.called, isTrue);
      expect(remote.lastBbox, [-50.0, -20.0, -49.0, -19.0]);
      expect(local.lastSaved?.id, 'IMG1');
    },
  );

  test(
    'Cenário 2: cache vazio + bbox e geometry null → retorna null, não chama remote',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: null,
      );

      final result = await repository.getLatestByFieldId(fieldId);

      expect(result, isNull);
      expect(remote.called, isFalse);
    },
  );

  test(
    'Cenário 3: cache vazio + geometry disponível → chama remote com geometry',
    () async {
      const fieldId = 'F1';
      const geometry =
          '{"type":"Polygon","coordinates":[[[-50,-20],[-49,-20],[-49,-19],[-50,-19],[-50,-20]]]}';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        geometry: geometry,
      );
      remote.nextReturn = const NdviImageModel(
        id: 'IMG1',
        fieldId: fieldId,
        imageDate: '2026-01-01',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-01-01',
        syncStatus: 0,
      );

      final result = await repository.getLatestByFieldId(fieldId);

      expect(result, isNotNull);
      expect(remote.called, isTrue);
      expect(remote.lastBbox, isNull);
      expect(remote.lastGeometry, geometry);
    },
  );

  test(
    'getByFieldId: cache vazio + geometry disponível → chama remote com geometry',
    () async {
      const fieldId = 'F1';
      const geometry =
          '{"type":"Polygon","coordinates":[[[-50,-20],[-49,-20],[-49,-19],[-50,-19],[-50,-20]]]}';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        geometry: geometry,
      );
      remote.nextReturn = const NdviImageModel(
        id: 'IMG1',
        fieldId: fieldId,
        imageDate: '2026-01-01',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-01-01',
        syncStatus: 0,
      );

      final result = await repository.getByFieldId(fieldId);

      expect(result, hasLength(1));
      expect(remote.called, isTrue);
      expect(remote.lastBbox, isNull);
      expect(remote.lastGeometry, geometry);
    },
  );

  test('Cenário 4: cache presente → retorna cache, NÃO chama remote', () async {
    const fieldId = 'F1';
    local.nextList = const [
      NdviImageModel(
        id: 'IMG_CACHE',
        fieldId: fieldId,
        imageDate: '2026-01-01',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-01-01',
        syncStatus: 0,
      ),
    ];

    final result = await repository.getLatestByFieldId(fieldId);

    expect(result?.id, 'IMG_CACHE');
    expect(remote.called, isFalse);
  });

  test(
    'getByFieldId: cache presente → retorna cache, NÃO chama remote',
    () async {
      const fieldId = 'F1';
      local.nextList = const [
        NdviImageModel(
          id: 'IMG_CACHE',
          fieldId: fieldId,
          imageDate: '2026-01-01',
          ndviMin: 0.1,
          ndviMax: 0.8,
          ndviMean: 0.5,
          source: 'sentinel',
          fetchedAt: '2026-01-01',
          syncStatus: 0,
        ),
      ];

      final result = await repository.getByFieldId(fieldId);

      expect(result.single.id, 'IMG_CACHE');
      expect(remote.called, isFalse);
    },
  );

  test(
    'cache planet_preview pede sentinel e grava no mesmo índice',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.nextList = const [
        NdviImageModel(
          id: 'PLANET',
          fieldId: fieldId,
          imageDate: '2026-09-12',
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'planet_preview',
          fetchedAt: '2026-09-12T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/planet.png',
        ),
      ];
      remote.nextReturn = const NdviImageModel(
        id: 'SENTINEL',
        fieldId: fieldId,
        imageDate: '2026-09-12',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.62,
        source: 'sentinel',
        fetchedAt: '2026-09-27T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/ndvi.png',
      );

      final result = await repository.getByFieldId(fieldId);

      expect(remote.called, isTrue);
      expect(remote.lastSource, 'sentinel');
      expect(remote.lastDate, '2026-09-12');
      expect(result.single.source, 'sentinel');
      expect(ndviIsColormapSource(result.single.source), isTrue);
      expect(local.lastSaved?.localPath, '/tmp/ndvi.png');

      remote.called = false;
      local.nextList = [local.lastSaved!];
      final again = await repository.getByFieldId(fieldId);
      expect(remote.called, isFalse);
      expect(again.single.source, 'sentinel');
    },
  );

  test(
    'cache sentinel colormap não chama remote',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.nextList = const [
        NdviImageModel(
          id: 'SENTINEL',
          fieldId: fieldId,
          imageDate: '2026-09-12',
          ndviMin: 0.1,
          ndviMax: 0.8,
          ndviMean: 0.62,
          source: 'sentinel',
          fetchedAt: '2026-09-27T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/ndvi.png',
        ),
      ];

      final result = await repository.getByFieldId(fieldId);

      expect(remote.called, isFalse);
      expect(result.single.source, 'sentinel');
      expect(ndviIsColormapSource(result.single.source), isTrue);
    },
  );

  test(
    'cache planet_preview com falha no retry devolve Preview RGB',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.nextList = const [
        NdviImageModel(
          id: 'PLANET',
          fieldId: fieldId,
          imageDate: '2026-09-12',
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'planet_preview',
          fetchedAt: '2026-09-12T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/planet.png',
        ),
      ];
      remote.throwOnFetch = true;

      final result = await repository.getByFieldId(fieldId);

      expect(remote.called, isTrue);
      expect(remote.lastSource, 'sentinel');
      expect(result, hasLength(1));
      expect(result.single.id, 'PLANET');
      expect(result.single.source, 'planet_preview');
      expect(ndviIsColormapSource(result.single.source), isFalse);
    },
  );

  test(
    'refreshByFieldId limpa _sentinelRetried e permite nova tentativa de sentinel',
    () async {
      const fieldId = 'F1';
      const date = '2026-09-12';
      const planetModel = NdviImageModel(
        id: 'PLANET',
        fieldId: fieldId,
        imageDate: date,
        ndviMin: 0,
        ndviMax: 0,
        ndviMean: 0,
        source: 'planet_preview',
        fetchedAt: '2026-09-12T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/planet.png',
      );
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.seed(planetModel);
      remote.throwOnFetch = true;

      // 1ª tentativa: falha e grava tentativa no _sentinelRetried
      await repository.ensureImageForDate(fieldId, date);
      expect(remote.fetchCount, 1);

      // 2ª tentativa sem limpar: não tenta sentinel de novo por causa do gate
      await repository.ensureImageForDate(fieldId, date);
      expect(remote.fetchCount, 1);

      // refreshByFieldId baixa de novo e limpa o gate daquele fieldId
      await repository.refreshByFieldId(fieldId);
      expect(remote.fetchCount, 2);

      // Re-sementeia planet no cache local para testar a tentativa de upgrade
      local.seed(planetModel);

      // 3ª tentativa: deve tentar o sentinel novamente porque _sentinelRetried foi limpo
      await repository.ensureImageForDate(fieldId, date);
      expect(remote.fetchCount, 3);
    },
  );

  test(
    'ensureImageForDate com planet_preview pede sentinel',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.seed(
        const NdviImageModel(
          id: 'PLANET',
          fieldId: fieldId,
          imageDate: '2026-09-12',
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'planet_preview',
          fetchedAt: '2026-09-12T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/planet.png',
        ),
      );
      remote.nextReturn = const NdviImageModel(
        id: 'SENTINEL',
        fieldId: fieldId,
        imageDate: '2026-09-12',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.62,
        source: 'sentinel',
        fetchedAt: '2026-09-27T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/ndvi.png',
      );

      final result = await repository.ensureImageForDate(fieldId, '2026-09-12');

      expect(remote.called, isTrue);
      expect(remote.lastSource, 'sentinel');
      expect(remote.lastDate, '2026-09-12');
      expect(result?.source, 'sentinel');
      expect(local.lastSaved?.localPath, '/tmp/ndvi.png');
    },
  );

  test(
    'refreshIndex com planet_preview pede sentinel na mesma chamada',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      remote.nextReturn = const NdviImageModel(
        id: 'PLANET',
        fieldId: fieldId,
        imageDate: '2026-09-12',
        ndviMin: 0,
        ndviMax: 0,
        ndviMean: 0,
        source: 'planet_preview',
        fetchedAt: '2026-09-12T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/planet.png',
      );
      remote.nextSentinelReturn = const NdviImageModel(
        id: 'SENTINEL',
        fieldId: fieldId,
        imageDate: '2026-09-12',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.62,
        source: 'sentinel',
        fetchedAt: '2026-09-27T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/ndvi.png',
      );

      final result = await repository.getByFieldId(fieldId);

      expect(remote.fetchCount, 2);
      expect(remote.lastSource, 'sentinel');
      expect(remote.lastDate, '2026-09-12');
      expect(result.single.source, 'sentinel');
      expect(local.lastSaved?.id, 'SENTINEL');
    },
  );

  test(
    'getByFieldId: sem bbox/geometry → retorna lista vazia e não chama remote',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
      );

      final result = await repository.getByFieldId(fieldId);

      expect(result, isEmpty);
      expect(remote.called, isFalse);
    },
  );

  test('getByFieldId: 404 com motivo devolve registro sem PNG', () async {
    const fieldId = 'F1';
    lookup.nextReturn = const FieldSummary(
      id: fieldId,
      name: 'Teste',
      farmId: 'FAZ1',
      bbox: [-50.0, -20.0, -49.0, -19.0],
    );
    remote.nextResult = const NdviRemoteFetchResult(
      degradedReason: 'cdse_process_failed',
    );

    final result = await repository.getByFieldId(fieldId);

    expect(result, hasLength(1));
    expect(result.single.localPath, isNull);
    expect(result.single.source, 'unavailable');
    expect(result.single.sentinelDegradedReason, 'cdse_process_failed');
    expect(
      ndviPreviewDisclaimer(
        result.single.source,
        sentinelDegradedReason: result.single.sentinelDegradedReason,
      ),
      'Processamento NDVI falhou nesta data.',
    );
    expect(remote.fetchCount, 1);
  });

  test('ensureImageForDate tenta de novo data gravada como unavailable', () async {
    const fieldId = 'F1';
    lookup.nextReturn = const FieldSummary(
      id: fieldId,
      name: 'Teste',
      farmId: 'FAZ1',
      bbox: [-50.0, -20.0, -49.0, -19.0],
    );
    local.seed(
      const NdviImageModel(
        id: 'F1_2026-10-18',
        fieldId: fieldId,
        imageDate: '2026-10-18',
        ndviMin: 0,
        ndviMax: 0,
        ndviMean: 0,
        source: 'unavailable',
        fetchedAt: '2026-10-18T00:00:00.000',
        syncStatus: 0,
        sentinelDegradedReason: 'cdse_process_failed',
      ),
    );

    remote.nextReturn = const NdviImageModel(
      id: 'F1_2026-10-18',
      fieldId: fieldId,
      imageDate: '2026-10-18',
      ndviMin: 0.1,
      ndviMax: 0.8,
      ndviMean: 0.5,
      source: 'sentinel',
      fetchedAt: '2026-10-19T00:00:00.000',
      syncStatus: 0,
      localPath: '/tmp/nova.png',
    );

    final image = await repository.ensureImageForDate(fieldId, '2026-10-18');

    expect(remote.fetchCount, 1);
    expect(image?.source, 'sentinel');
    expect(image?.localPath, '/tmp/nova.png');
  });

  test('getByFieldId: retorno remoto null degrada para lista vazia', () async {
    const fieldId = 'F1';
    lookup.nextReturn = const FieldSummary(
      id: fieldId,
      name: 'Teste',
      farmId: 'FAZ1',
      bbox: [-50.0, -20.0, -49.0, -19.0],
    );

    final result = await repository.getByFieldId(fieldId);

    expect(result, isEmpty);
    expect(remote.called, isTrue);
    expect(local.lastSaved, isNull);
  });

  test(
    'getLatestByFieldId materializa a data mais nova antes da cena velha com PNG',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.nextList = const [
        NdviImageModel(
          id: 'F1_2026-11-22',
          fieldId: fieldId,
          imageDate: '2026-11-22',
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'sentinel',
          fetchedAt: '2026-11-24T00:00:00',
          syncStatus: 0,
        ),
        NdviImageModel(
          id: 'F1_2026-10-01',
          fieldId: fieldId,
          imageDate: '2026-10-01',
          ndviMin: 0.1,
          ndviMax: 0.8,
          ndviMean: 0.5,
          source: 'sentinel',
          fetchedAt: '2026-10-02T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/old.png',
        ),
      ];
      remote.nextReturn = const NdviImageModel(
        id: 'F1_2026-11-22',
        fieldId: fieldId,
        imageDate: '2026-11-22',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.6,
        source: 'sentinel',
        fetchedAt: '2026-11-24T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/new.png',
      );

      final latest = await repository.getLatestByFieldId(fieldId);

      expect(remote.lastDate, '2026-11-22');
      expect(ndviImageDateKey(latest!.imageDate), '2026-11-22');
      expect(latest.localPath, '/tmp/new.png');
    },
  );

  test(
    'getLatestByFieldId cai na cena velha só quando a nova falha',
    () async {
      const fieldId = 'F1';
      lookup.nextReturn = const FieldSummary(
        id: fieldId,
        name: 'Teste',
        farmId: 'FAZ1',
        bbox: [-50.0, -20.0, -49.0, -19.0],
      );
      local.nextList = const [
        NdviImageModel(
          id: 'F1_2026-11-22',
          fieldId: fieldId,
          imageDate: '2026-11-22',
          ndviMin: 0,
          ndviMax: 0,
          ndviMean: 0,
          source: 'sentinel',
          fetchedAt: '2026-11-24T00:00:00',
          syncStatus: 0,
        ),
        NdviImageModel(
          id: 'F1_2026-10-01',
          fieldId: fieldId,
          imageDate: '2026-10-01',
          ndviMin: 0.1,
          ndviMax: 0.8,
          ndviMean: 0.5,
          source: 'sentinel',
          fetchedAt: '2026-10-02T00:00:00',
          syncStatus: 0,
          localPath: '/tmp/old.png',
        ),
      ];
      remote.nextResult = const NdviRemoteFetchResult(
        degradedReason: 'cdse_process_failed',
      );

      final latest = await repository.getLatestByFieldId(fieldId);

      expect(ndviImageDateKey(latest!.imageDate), '2026-10-01');
    },
  );

  test('getLatestByFieldId sem rede cai na cena velha com PNG', () async {
    const fieldId = 'F1';
    lookup.nextReturn = const FieldSummary(
      id: fieldId,
      name: 'Teste',
      farmId: 'FAZ1',
      bbox: [-50.0, -20.0, -49.0, -19.0],
    );
    local.nextList = const [
      NdviImageModel(
        id: 'F1_2026-11-22',
        fieldId: fieldId,
        imageDate: '2026-11-22',
        ndviMin: 0,
        ndviMax: 0,
        ndviMean: 0,
        source: 'sentinel',
        fetchedAt: '2026-11-24T00:00:00',
        syncStatus: 0,
      ),
      NdviImageModel(
        id: 'F1_2026-10-01',
        fieldId: fieldId,
        imageDate: '2026-10-01',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-10-02T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/old.png',
      ),
    ];
    remote.throwOnFetch = true;

    final latest = await repository.getLatestByFieldId(fieldId);

    expect(ndviImageDateKey(latest!.imageDate), '2026-10-01');
  });

  test('getByFieldId junta ISO legado e chave civil do mesmo dia', () async {
    const fieldId = 'F1';
    local.nextList = const [
      NdviImageModel(
        id: 'legacy',
        fieldId: fieldId,
        imageDate: '2026-11-22T00:00:00.000Z',
        ndviMin: 0,
        ndviMax: 0,
        ndviMean: 0,
        source: 'sentinel',
        fetchedAt: '2026-11-22T00:00:00',
        syncStatus: 0,
      ),
      NdviImageModel(
        id: 'novo',
        fieldId: fieldId,
        imageDate: '2026-11-22',
        ndviMin: 0.1,
        ndviMax: 0.8,
        ndviMean: 0.5,
        source: 'sentinel',
        fetchedAt: '2026-11-22T00:00:00',
        syncStatus: 0,
        localPath: '/tmp/ndvi.png',
      ),
    ];

    final result = await repository.getByFieldId(fieldId);

    expect(result, hasLength(1));
    expect(result.single.id, 'novo');
  });

  test('getByFieldId: falha remota propaga exceção para UI', () async {
    const fieldId = 'F1';
    lookup.nextReturn = const FieldSummary(
      id: fieldId,
      name: 'Teste',
      farmId: 'FAZ1',
      bbox: [-50.0, -20.0, -49.0, -19.0],
    );
    remote.throwOnFetch = true;

    expect(
      () => repository.getByFieldId(fieldId),
      throwsA(isA<Exception>()),
    );
  });
}
