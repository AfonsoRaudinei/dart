import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/contracts/i_drawing_sync_quota.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_remote_store.dart';
import 'package:soloforte_app/modules/drawing/data/drawing_sync_quota_exemptions.dart';
import 'package:soloforte_app/modules/drawing/data/drawing_sync_quota_gate.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

class _FakeQuota implements IDrawingSyncQuota {
  _FakeQuota(this._limit);
  final int? _limit;
  @override
  int? get cloudTalhaoLimit => _limit;
}

class _AlwaysExempt extends DrawingSyncQuotaExemptions {
  @override
  Future<bool> isExempt({required String drawingId, String? clienteId}) async {
    return drawingId == 'exempt-1';
  }
}

class _StubLocal extends DrawingLocalStore {
  @override
  Future<Set<String>> listSyncedActiveDrawingIds() async => {};
}

class _StubRemote extends DrawingRemoteStore {
  @override
  Future<List<DrawingFeature>> fetchUpdates(DateTime? lastSync) async => [];
}

DrawingFeature _feature(String id, {String? clienteId}) {
  final now = DateTime.utc(2026, 1, 1);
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
      createdAt: now,
      updatedAt: now,
      clienteId: clienteId,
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

  group('DrawingSyncQuotaGate.allowsPush', () {
    test('limite 1 bloqueia segundo id novo', () async {
      final gate = DrawingSyncQuotaGate(
        quota: _FakeQuota(1),
        localStore: _StubLocal(),
        remoteStore: _StubRemote(),
        exemptions: _AlwaysExempt(),
      );
      final existing = {'remote-1'};
      expect(
        await gate.allowsPush(
          feature: _feature('remote-1'),
          remoteActiveIds: existing,
          occupiedCount: 1,
        ),
        isTrue,
      );
      expect(
        await gate.allowsPush(
          feature: _feature('new-2'),
          remoteActiveIds: existing,
          occupiedCount: 1,
        ),
        isFalse,
      );
    });

    test('isento ignora teto', () async {
      final gate = DrawingSyncQuotaGate(
        quota: _FakeQuota(0),
        localStore: _StubLocal(),
        remoteStore: _StubRemote(),
        exemptions: _AlwaysExempt(),
      );
      expect(
        await gate.allowsPush(
          feature: _feature('exempt-1'),
          remoteActiveIds: const {},
          occupiedCount: 99,
        ),
        isTrue,
      );
    });
  });
}