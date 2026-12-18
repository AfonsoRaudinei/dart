import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/infra/drawing_owned_copy_writer_adapter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const userId = 'consultor-recebe';

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('drawing_owned_copy');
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
    LocalSessionIdentity.remember(userId);
    DrawingLocalIdentityStore.resetEphemeralStateForTest();
    final db = await DatabaseHelper.instance.database;
    await db.delete('drawings');
  });

  tearDown(LocalSessionIdentity.resetForTesting);

  test('grava cópia própria sem prefixo vinc_', () async {
    final adapter = DrawingOwnedCopyWriterAdapter(DrawingLocalStore());
    final localId = await adapter.insertOwnedSharedCopy(
      sourceDrawing: {
        'id': 'draw-1',
        'created_at': '2026-01-01T00:00:00.000Z',
        'updated_at': '2026-01-01T00:00:00.000Z',
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            [
              [0, 0],
              [0, 1],
              [1, 1],
              [0, 0],
            ],
          ],
        },
        'properties': {
          'nome': 'Talhão 1',
          'tipo': 'talhao',
          'origem': 'desenhado',
          'status': 'finalizado',
          'autor_id': 'dono',
          'autor_tipo': 'consultor',
          'cliente_id': 'origem-1',
          'fazenda_id': 'farm-1',
          'area_ha': 8,
          'versao': 1,
          'ativo': true,
        },
      },
      localDrawingId: 'local-draw-1',
      localClientId: 'local-client-1',
      localFarmId: 'local-farm-1',
      userId: userId,
    );

    expect(localId, 'local-draw-1');
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'drawings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(rows, hasLength(1));
    expect(rows.first['id'], 'local-draw-1');
    expect(rows.first['id'], isNot(startsWith('vinc_')));
    expect(rows.first['cliente_id'], 'local-client-1');
    expect(rows.first['fazenda_id'], 'local-farm-1');
    expect(rows.first['sync_status'], 'pending_sync');
  });
}
