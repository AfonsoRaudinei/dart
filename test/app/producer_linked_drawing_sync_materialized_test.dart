import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/app/producer_linked_drawing_sync_service.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeSupabaseClient implements SupabaseClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLinkRepository extends ProducerLinkRepository {
  _FakeLinkRepository(super.client, this.clientIds);

  final List<String> clientIds;

  @override
  Future<List<String>> loadAuthorizedClientIdsForDrawings() async => clientIds;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const consultantId = 'consultor-recebe';
  const producerId = 'produtor-recebe';
  const ownerId = 'consultor-dono';
  const sourceClientId = 'origem-1';

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('linked_draw_materialized');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => tempDir.path);
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
    await DatabaseHelper.instance.database;
  });

  setUp(() async {
    LocalSessionIdentity.resetForTesting();
    DrawingLocalIdentityStore.resetEphemeralStateForTest();
    final db = await DatabaseHelper.instance.database;
    await db.delete('shared_consultant_cadastros');
    await db.delete('shared_consultant_cadastro_ids');
    await db.delete('drawings');
  });

  tearDown(LocalSessionIdentity.resetForTesting);

  test(
    'depois da cópia própria o pull vinculado não grava vinc_ daquele cliente',
    () async {
      LocalSessionIdentity.remember(consultantId);
      final db = await DatabaseHelper.instance.database;
      await db.insert('shared_consultant_cadastros', {
        'user_id': consultantId,
        'source_client_id': sourceClientId,
        'local_client_id': 'local-origem-1',
        'source_consultor_user_id': ownerId,
        'created_at': '2026-12-17T00:00:00.000Z',
      });

      final store = DrawingLocalStore();
      await store.insertOwnedSharedCopy(
        _ownedCopy(id: 'local-draw-1', clientId: 'local-origem-1'),
      );
      await store.insertLinkedMirror(_remoteFeature());

      var fetched = false;
      final supabase = _FakeSupabaseClient();
      final service = ProducerLinkedDrawingSyncService(
        supabase: supabase,
        linkRepository: _FakeLinkRepository(supabase, [sourceClientId]),
        localStore: store,
        fetchLinkedDrawingRows: (_) async {
          fetched = true;
          return [_remoteRow()];
        },
      );

      await service.pullLinkedDrawings();

      expect(fetched, isFalse);
      final rows = await db.query(
        'drawings',
        where: 'user_id = ?',
        whereArgs: [consultantId],
      );
      expect(rows.map((row) => row['id']), ['local-draw-1']);
      expect(
        rows.where((row) => (row['id'] as String).startsWith('vinc_')),
        isEmpty,
      );
    },
  );

  test(
    'mapa de ids do cliente sem origem concluída não grava vinc_ no pull',
    () async {
      LocalSessionIdentity.remember(consultantId);
      final db = await DatabaseHelper.instance.database;
      await db.insert('shared_consultant_cadastro_ids', {
        'user_id': consultantId,
        'source_client_id': sourceClientId,
        'kind': 'client',
        'source_id': sourceClientId,
        'local_id': 'local-origem-1',
      });

      final store = DrawingLocalStore();
      await store.insertLinkedMirror(_remoteFeature());

      var fetched = false;
      final supabase = _FakeSupabaseClient();
      final service = ProducerLinkedDrawingSyncService(
        supabase: supabase,
        linkRepository: _FakeLinkRepository(supabase, [sourceClientId]),
        localStore: store,
        fetchLinkedDrawingRows: (_) async {
          fetched = true;
          return [_remoteRow()];
        },
      );

      await service.pullLinkedDrawings();

      expect(fetched, isFalse);
      final rows = await db.query(
        'drawings',
        where: 'user_id = ?',
        whereArgs: [consultantId],
      );
      expect(
        rows.where((row) => (row['id'] as String).startsWith('vinc_')),
        isEmpty,
      );
    },
  );

  test('produtor ainda grava a cópia vinc_', () async {
    LocalSessionIdentity.remember(producerId);
    final store = DrawingLocalStore();
    final supabase = _FakeSupabaseClient();
    final service = ProducerLinkedDrawingSyncService(
      supabase: supabase,
      linkRepository: _FakeLinkRepository(supabase, [sourceClientId]),
      localStore: store,
      fetchLinkedDrawingRows: (_) async => [_remoteRow()],
    );

    await service.pullLinkedDrawings();

    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'drawings',
      where: 'user_id = ?',
      whereArgs: [producerId],
    );
    expect(rows, hasLength(1));
    expect(rows.single['id'], 'vinc_draw-1');
    expect(rows.single['subtipo'], 'vinculo_leitura');
    expect(rows.single['cliente_id'], sourceClientId);
  });
}

DrawingFeature _ownedCopy({required String id, required String clientId}) {
  final source = _remoteFeature();
  return DrawingFeature(
    id: id,
    geometry: source.geometry,
    properties: source.properties.copyWith(
      clienteId: clientId,
      syncStatus: SyncStatus.pending_sync,
    ),
  );
}

DrawingFeature _remoteFeature() {
  final now = DateTime.utc(2026, 12, 17);
  return DrawingFeature(
    id: 'draw-1',
    geometry: DrawingPolygon(
      coordinates: [
        [
          [-48.0, -10.0],
          [-47.9, -10.0],
          [-47.9, -9.9],
          [-48.0, -10.0],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: 'Talhão 1',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.aprovado,
      autorId: 'consultor-dono',
      autorTipo: AuthorType.consultor,
      clienteId: 'origem-1',
      areaHa: 8,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

Map<String, dynamic> _remoteRow() {
  return {
    'id': 'draw-1',
    'user_id': 'consultor-dono',
    'deleted_at': null,
    'created_at': '2026-12-17T00:00:00.000Z',
    'updated_at': '2026-12-17T00:00:00.000Z',
    'geometry': {
      'type': 'Polygon',
      'coordinates': [
        [
          [-48.0, -10.0],
          [-47.9, -10.0],
          [-47.9, -9.9],
          [-48.0, -10.0],
        ],
      ],
    },
    'properties': {
      'nome': 'Talhão 1',
      'tipo': 'talhao',
      'origem': 'desenho_manual',
      'status': 'aprovado',
      'autor_id': 'consultor-dono',
      'autor_tipo': 'consultor',
      'cliente_id': 'origem-1',
      'area_ha': 8,
      'versao': 1,
      'ativo': true,
    },
  };
}
