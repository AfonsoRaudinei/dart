import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/ndvi_repository_impl.dart';

const _field = FieldSummary(
  id: 'F1',
  name: 'Talhão',
  farmId: 'FAZ1',
  bbox: [-50.0, -20.0, -49.0, -19.0],
);

/// Formato gravado antes da v65: uma chave por talhão, sem índice.
String _legacyFingerprint(NdviSpectralIndex index) =>
    ndviOriginFingerprintWithTier(_field, false, spectralIndex: index);

class _Local implements NdviLocalDatasource {
  @override
  Future<List<NdviImageModel>> getAll(
    String fieldId, {
    NdviSpectralIndex? spectralIndex,
  }) async => const [
    NdviImageModel(
      id: 'F1_2026-12-01',
      fieldId: 'F1',
      imageDate: '2026-12-01',
      ndviMin: 0.1,
      ndviMax: 0.8,
      ndviMean: 0.5,
      source: 'sentinel',
      fetchedAt: '2026-12-01T00:00:00',
      syncStatus: 0,
      localPath: '/tmp/a.png',
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OfflineRemote implements NdviRemoteDatasource {
  @override
  Future<NdviRemoteFetchResult?> fetchNdvi({
    required String fieldId,
    List<double>? bbox,
    String? geometry,
    String? date,
    String source = 'auto',
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async => throw Exception('sem rede');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Lookup implements IFieldLookup {
  @override
  Future<FieldSummary?> findById(String fieldId) async => _field;

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];

  @override
  Future<List<FieldSummary>> listAll() async => const [];
}

void main() {
  late SharedPreferences prefs;
  late PreferencesNdviCachePolicy policy;

  Future<void> seedLegacy(NdviSpectralIndex index, {Duration? age}) async {
    SharedPreferences.setMockInitialValues({
      'ndvi_fp_F1': _legacyFingerprint(index),
      'ndvi_sync_F1': DateTime.now()
          .subtract(age ?? const Duration(hours: 25))
          .toIso8601String(),
    });
    prefs = await SharedPreferences.getInstance();
    policy = PreferencesNdviCachePolicy(PreferencesService(prefs));
  }

  test('após o upgrade, sem rede, a imagem salva continua visível', () async {
    await seedLegacy(NdviSpectralIndex.ndvi);
    final repo = NdviRepositoryImpl(
      _Local(),
      _OfflineRemote(),
      _Lookup(),
      cachePolicy: policy,
    );

    final images = await repo.getByFieldId('F1');

    expect(images.single.localPath, '/tmp/a.png');
    expect(prefs.getString('ndvi_fp_F1_ndvi'), isNotNull);
    expect(prefs.containsKey('ndvi_fp_F1'), isFalse);
    expect(prefs.containsKey('ndvi_sync_F1'), isFalse);
  });

  test('chave antiga só vale para o índice do fingerprint', () async {
    await seedLegacy(NdviSpectralIndex.ndre, age: Duration.zero);

    expect(
      await policy.check('F1', _legacyFingerprint(NdviSpectralIndex.ndvi)),
      NdviCacheStatus.originChanged,
    );
    expect(
      await policy.check('F1', _legacyFingerprint(NdviSpectralIndex.ndre)),
      NdviCacheStatus.fresh,
    );
  });

  test(
    'markSynced de outro índice preserva o que a chave antiga tinha',
    () async {
      await seedLegacy(NdviSpectralIndex.ndvi, age: Duration.zero);

      await policy.markSynced('F1', _legacyFingerprint(NdviSpectralIndex.ndmi));

      expect(
        await policy.check('F1', _legacyFingerprint(NdviSpectralIndex.ndvi)),
        NdviCacheStatus.fresh,
      );
    },
  );

  test('retarget leva a chave antiga para o id novo', () async {
    await seedLegacy(NdviSpectralIndex.ndvi, age: Duration.zero);

    await policy.retargetField('F1', 'F2');

    expect(
      await policy.check('F2', _legacyFingerprint(NdviSpectralIndex.ndvi)),
      NdviCacheStatus.fresh,
    );
    expect(prefs.containsKey('ndvi_fp_F1'), isFalse);
  });

  test('invalidação não deixa a chave antiga voltar', () async {
    await seedLegacy(NdviSpectralIndex.ndvi, age: Duration.zero);

    await policy.clear('F1');

    expect(
      await policy.check('F1', _legacyFingerprint(NdviSpectralIndex.ndvi)),
      NdviCacheStatus.originChanged,
    );
    expect(prefs.getKeys(), isEmpty);
  });
}
