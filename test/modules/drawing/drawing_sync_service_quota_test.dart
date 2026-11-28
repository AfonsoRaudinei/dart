import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/contracts/i_drawing_sync_quota.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_remote_store.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_sync_service.dart';
import 'package:soloforte_app/modules/drawing/data/drawing_sync_quota_exemptions.dart';
import 'package:soloforte_app/modules/drawing/data/drawing_sync_quota_gate.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/models/teste_execucao.dart';

class _BronzeQuota implements IDrawingSyncQuota {
  @override
  int? get cloudTalhaoLimit => 1;
}

class _NoExempt extends DrawingSyncQuotaExemptions {
  @override
  Future<bool> isExempt({required String drawingId, String? clienteId}) async {
    return false;
  }
}

DrawingFeature _pending(String id, DateTime createdAt) {
  return DrawingFeature(
    id: id,
    geometry: DrawingPolygon(
      coordinates: [
        [
          [-48.0, -10.0],
          [-47.99, -10.0],
          [-47.99, -9.99],
          [-48.0, -10.0],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: id,
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'u1',
      autorTipo: AuthorType.consultor,
      areaHa: 1,
      versao: 1,
      ativo: true,
      syncStatus: SyncStatus.pending_sync,
      createdAt: createdAt,
      updatedAt: createdAt,
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
  });

  test('cota 1 envia o mais antigo e omite o segundo', () async {
    final pending = [
      _pending('newer', DateTime.utc(2026, 2, 1)),
      _pending('older', DateTime.utc(2026, 1, 1)),
    ];
    final local = _QuotaTestLocalStore(pending: pending);
    final remote = _QuotaTestRemoteStore();
    final gate = DrawingSyncQuotaGate(
      quota: _BronzeQuota(),
      localStore: local,
      remoteStore: remote,
      exemptions: _NoExempt(),
    );
    final service = DrawingSyncService(
      localStore: local,
      remoteStore: remote,
      quotaGate: gate,
      testeLocalStore: _FakeTesteExecucaoLocalStore(),
      testeRemoteStore: _FakeTesteExecucaoRemoteStore(),
    );

    final result = await service.synchronize();

    expect(remote.pushedIds, ['older']);
    expect(result.quotaOmitted, 1);
    expect(
      local.updated.where((f) => f.properties.syncStatus == SyncStatus.synced),
      hasLength(1),
    );
    expect(
      pending.any((f) => f.id == 'newer' && f.properties.syncStatus == SyncStatus.pending_sync),
      isTrue,
    );
  });
}

class _QuotaTestLocalStore extends DrawingLocalStore {
  _QuotaTestLocalStore({required this.pending});

  final List<DrawingFeature> pending;
  final List<DrawingFeature> updated = [];

  @override
  Future<List<DrawingFeature>> getPendingSync() async => pending;

  @override
  Future<Set<String>> listSyncedActiveDrawingIds() async => {};

  @override
  Future<void> update(DrawingFeature feature) async {
    updated.add(feature);
  }

  @override
  Future<DrawingFeature?> getByIdForSync(String id) async => null;

  @override
  Future<void> insert(DrawingFeature feature) async {}
}

class _QuotaTestRemoteStore extends DrawingRemoteStore {
  final List<String> pushedIds = [];
  final List<DrawingFeature> _remote = [];

  @override
  Future<void> push(DrawingFeature feature) async {
    pushedIds.add(feature.id);
    _remote.add(feature);
  }

  @override
  Future<List<DrawingFeature>> fetchUpdates(DateTime? lastSync) async => const [];
}

class _FakeTesteExecucaoLocalStore extends TesteExecucaoLocalStore {
  @override
  Future<List<TesteExecucao>> getPendingSync() async => const [];

  @override
  Future<TesteExecucao?> getById(String id) async => null;

  @override
  Future<void> insert(TesteExecucao row) async {}

  @override
  Future<void> update(TesteExecucao row) async {}
}

class _FakeTesteExecucaoRemoteStore extends TesteExecucaoRemoteStore {
  @override
  Future<List<TesteExecucao>> fetchUpdates(DateTime? lastSync) async => const [];
}