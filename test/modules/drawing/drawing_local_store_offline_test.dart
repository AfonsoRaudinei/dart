import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  late Database db;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('drawing_store_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory' ||
              call.method == 'getApplicationDocumentsPath') {
            return tempDir.path;
          }
          return tempDir.path;
        });
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
    db = await DatabaseHelper.instance.database;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DrawingLocalIdentityStore.resetEphemeralStateForTest();
    LocalSessionIdentity.resetForTesting();
    await db.delete('drawings');
  });

  tearDown(LocalSessionIdentity.resetForTesting);

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('desenha offline e relê depois com previsibilidade local', () async {
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final store = DrawingLocalStore(
      identityStore: DrawingLocalIdentityStore(preferences: prefs),
    );
    final feature = _feature('drawing-offline-1');

    await store.insert(feature);

    final byId = await DrawingLocalStore(
      identityStore: DrawingLocalIdentityStore(preferences: prefs),
    ).getById('drawing-offline-1');
    final all = await store.getAll();

    expect(byId, isNotNull);
    expect(byId!.id, 'drawing-offline-1');
    expect(byId.properties.syncStatus, SyncStatus.local_only);
    expect(all.map((item) => item.id), contains('drawing-offline-1'));
  });

  test('delete synced marca deleted_local e entra na fila de sync', () async {
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final store = DrawingLocalStore(
      identityStore: DrawingLocalIdentityStore(preferences: prefs),
    );
    LocalSessionIdentity.remember('user-drawing-1');
    final feature = _feature(
      'drawing-delete-synced',
      syncStatus: SyncStatus.synced,
    );

    await store.insert(feature);
    await store.delete('drawing-delete-synced');

    expect(await store.getById('drawing-delete-synced'), isNull);
    final pending = await store.getPendingSync();
    expect(pending.map((f) => f.id), contains('drawing-delete-synced'));
    expect(
      pending
          .firstWhere((f) => f.id == 'drawing-delete-synced')
          .properties
          .syncStatus,
      SyncStatus.deleted_local,
    );
  });

  test(
    'currentUser indisponível no bootstrap não gera perda silenciosa',
    () async {
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final store = DrawingLocalStore(
        identityStore: DrawingLocalIdentityStore(preferences: prefs),
      );
      final feature = _feature(
        'drawing-offline-2',
        syncStatus: SyncStatus.pending_sync,
      );

      await store.insert(feature);

      final raw = await db.query(
        'drawings',
        where: 'id = ?',
        whereArgs: ['drawing-offline-2'],
      );
      final reread = await store.getById('drawing-offline-2');

      expect(raw.single['user_id'], '');
      expect(raw.single['sync_status'], 'local_only');
      expect(reread, isNotNull);
      expect(reread!.properties.syncStatus, SyncStatus.local_only);
    },
  );

  test('login adota só desenho com user_id vazio', () async {
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final store = DrawingLocalStore(
      identityStore: DrawingLocalIdentityStore(preferences: prefs),
    );
    await store.insert(_feature('drawing-orphan'));
    await store.insert(_feature('drawing-other'));
    await store.insert(_feature('drawing-tomb'));
    await db.update(
      'drawings',
      {'user_id': 'user-other'},
      where: 'id = ?',
      whereArgs: ['drawing-other'],
    );
    await db.update(
      'drawings',
      {'sync_status': SyncStatus.deleted_local.toJson()},
      where: 'id = ?',
      whereArgs: ['drawing-tomb'],
    );

    final adopted = await store.adoptOrphanDrawings('user-me');

    final orphan = await db.query(
      'drawings',
      where: 'id = ?',
      whereArgs: ['drawing-orphan'],
    );
    final other = await db.query(
      'drawings',
      where: 'id = ?',
      whereArgs: ['drawing-other'],
    );
    final tomb = await db.query(
      'drawings',
      where: 'id = ?',
      whereArgs: ['drawing-tomb'],
    );

    expect(adopted, 2);
    expect(orphan.single['user_id'], 'user-me');
    expect(orphan.single['sync_status'], SyncStatus.pending_sync.toJson());
    expect(other.single['user_id'], 'user-other');
    expect(other.single['sync_status'], SyncStatus.local_only.toJson());
    expect(tomb.single['user_id'], 'user-me');
    expect(tomb.single['sync_status'], SyncStatus.deleted_local.toJson());
  });

  test('deleteLinkedMirrorsForClient só apaga vinc_ da sessão', () async {
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final store = DrawingLocalStore(
      identityStore: DrawingLocalIdentityStore(preferences: prefs),
    );
    LocalSessionIdentity.remember('user-a');
    final mirrorA = DrawingFeature(
      id: 'vinc_field-a',
      geometry: _feature('field-a').geometry,
      properties: _feature('field-a').properties.copyWith(
        subtipo: 'vinculo_leitura',
        clienteId: 'cliente-1',
        syncStatus: SyncStatus.synced,
      ),
    );
    await store.insert(mirrorA);

    LocalSessionIdentity.remember('user-b');
    final mirrorB = DrawingFeature(
      id: 'vinc_field-b',
      geometry: _feature('field-b').geometry,
      properties: _feature('field-b').properties.copyWith(
        subtipo: 'vinculo_leitura',
        clienteId: 'cliente-1',
        syncStatus: SyncStatus.synced,
      ),
    );
    await store.insert(mirrorB);

    LocalSessionIdentity.remember('user-a');
    await store.deleteLinkedMirrorsForClient('cliente-1');

    final rows = await db.query('drawings', columns: ['id'], orderBy: 'id');
    expect(rows.map((row) => row['id']), ['vinc_field-b']);
  });

  test('cópia do vínculo fica no mapa e fora do sync', () async {
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final store = DrawingLocalStore(
      identityStore: DrawingLocalIdentityStore(preferences: prefs),
    );
    LocalSessionIdentity.remember('user-drawing-1');
    final source = _feature('vinc_source-1', syncStatus: SyncStatus.synced);
    final mirror = DrawingFeature(
      id: source.id,
      geometry: source.geometry,
      properties: source.properties.copyWith(subtipo: 'vinculo_leitura'),
    );

    await store.insert(mirror);

    expect(await store.getAll(), isEmpty);
    expect(await store.getPendingSync(), isEmpty);
    final loaded = await store.getActiveLinkedMirrors();
    expect(loaded.map((item) => item.id), ['vinc_source-1']);
    expect(loaded.single.isLinkedMirror, isTrue);
  });
}

DrawingFeature _feature(
  String id, {
  SyncStatus syncStatus = SyncStatus.local_only,
}) {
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
      nome: 'Talhão $id',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'user-1',
      autorTipo: AuthorType.consultor,
      areaHa: 1.2,
      versao: 1,
      ativo: true,
      createdAt: DateTime.utc(2026, 7, 20, 12),
      updatedAt: DateTime.utc(2026, 7, 20, 12),
      syncStatus: syncStatus,
    ),
  );
}
