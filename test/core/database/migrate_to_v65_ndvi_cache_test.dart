import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_schema_utils.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ndvi_cache_v64_fixture.dart';

/// Upgrade v64 → v65 pelo [DatabaseHelper] de produção (ADR-082).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('migrate_v65_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => tempDir.path);
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await tempDir.delete(recursive: true);
  });

  test('NDVI, NDRE e NDMI mantêm id e local_path e o backup some', () async {
    final seeded = await databaseFactory.openDatabase(
      join(tempDir.path, 'soloforte.db'),
      options: OpenDatabaseOptions(
        version: 64,
        onCreate: (db, _) async {
          await createNdviCacheV64(db);
          for (final row in ndviV64Rows) {
            await db.insert('ndvi_cache', row);
          }
        },
      ),
    );
    await seeded.close();

    final db = await DatabaseHelper.instance.database;
    addTearDown(db.close);

    expect(await db.getVersion(), 65);
    final rows = await db.query('ndvi_cache', orderBy: 'image_date');
    expect(
      [
        for (final row in rows)
          [row['id'], row['spectral_index'], row['local_path']],
      ],
      [
        ['f1_2026-12-01', 'ndvi', '/docs/ndvi/f1_2026-12-01.png'],
        ['f1_2026-12-02_ndre', 'ndre', '/docs/ndvi/f1_2026-12-02_ndre.png'],
        ['f1_2026-12-03_ndmi', 'ndmi', '/docs/ndvi/f1_2026-12-03_ndmi.png'],
      ],
    );
    expect(
      await DatabaseSchemaUtils.tableExists(db, 'ndvi_cache_v64_legacy'),
      isFalse,
    );
    expect(await ndviIndexes(db), [
      'idx_ndvi_cache_field',
      'idx_ndvi_cache_spectral',
    ]);
  });
}
