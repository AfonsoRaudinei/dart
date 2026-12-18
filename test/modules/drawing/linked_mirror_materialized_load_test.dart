import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_migrations_v63.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const consultantId = 'consultor-recebe';
  const producerId = 'produtor-recebe';
  const sourceClientId = 'origem-1';

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('linked_mirror_load');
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
    await db.delete('drawings');
  });

  tearDown(LocalSessionIdentity.resetForTesting);

  test(
    'loadFeatures não recoloca vinc_ de cliente de origem já materializado',
    () async {
      LocalSessionIdentity.remember(consultantId);
      final store = DrawingLocalStore();
      await store.insertOwnedSharedCopy(
        _ownedCopy(id: 'local-draw-1', clientId: 'local-origem-1'),
      );
      await store.insertLinkedMirror(_sourceFeature());

      final controller = DrawingController(
        repository: DrawingRepository(localStore: store),
      );
      addTearDown(controller.dispose);
      await _waitForLoad(controller);
      expect(
        controller.features.map((feature) => feature.id),
        contains('vinc_draw-1'),
      );

      final db = await DatabaseHelper.instance.database;
      await db.insert('shared_consultant_cadastros', {
        'user_id': consultantId,
        'source_client_id': sourceClientId,
        'local_client_id': 'local-origem-1',
        'source_consultor_user_id': 'consultor-dono',
        'created_at': '2026-12-17T00:00:00.000Z',
      });

      await controller.loadFeatures();

      expect(controller.features.map((feature) => feature.id), [
        'local-draw-1',
      ]);
      expect(
        controller.features.where((feature) => feature.isLinkedMirror),
        isEmpty,
      );
    },
  );

  test('produtor continua vendo a cópia vinc_ no loadFeatures', () async {
    LocalSessionIdentity.remember(producerId);
    final store = DrawingLocalStore();
    await store.insertLinkedMirror(_sourceFeature());

    final controller = DrawingController(
      repository: DrawingRepository(localStore: store),
    );
    addTearDown(controller.dispose);
    await controller.loadFeatures();

    expect(controller.features.map((feature) => feature.id), ['vinc_draw-1']);
    expect(controller.features.single.isLinkedMirror, isTrue);
  });

  test('tabela de origem ausente trata materializado como vazio', () async {
    LocalSessionIdentity.remember(producerId);
    final db = await DatabaseHelper.instance.database;
    await db.execute('DROP TABLE IF EXISTS shared_consultant_cadastros');
    final store = DrawingLocalStore();
    try {
      expect(await store.loadMaterializedSharedSourceClientIds(), isEmpty);
    } finally {
      await DatabaseMigrationsV63.migrateToV63(db);
    }
  });
}

Future<void> _waitForLoad(DrawingController controller) async {
  for (var i = 0; i < 20; i++) {
    if (controller.features.isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

DrawingFeature _ownedCopy({required String id, required String clientId}) {
  final source = _sourceFeature();
  return DrawingFeature(
    id: id,
    geometry: source.geometry,
    properties: source.properties.copyWith(
      clienteId: clientId,
      syncStatus: SyncStatus.pending_sync,
    ),
  );
}

DrawingFeature _sourceFeature() {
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
