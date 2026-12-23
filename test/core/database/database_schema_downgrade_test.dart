import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_schema_downgrade_exception.dart';
import 'package:soloforte_app/core/database/database_schema_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUpAll(() {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('schema_downgrade_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => tempDir.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<String> solofortePath() async => join(tempDir.path, 'soloforte.db');

  Future<void> writeMarkerDatabase({required int version}) async {
    final path = await solofortePath();
    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE downgrade_marker ('
            'id INTEGER PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.insert('downgrade_marker', {
            'id': 1,
            'value': 'keep-me',
          });
        },
      ),
    );
    await db.close();
  }

  Future<String?> readMarker() async {
    final path = await solofortePath();
    final db = await databaseFactory.openDatabase(path);
    try {
      final rows = await db.query(
        'downgrade_marker',
        where: 'id = ?',
        whereArgs: [1],
      );
      if (rows.isEmpty) return null;
      return rows.single['value'] as String?;
    } finally {
      await db.close();
    }
  }

  test('downgrade 65 → 64 migra ndvi_cache (ADR-082)', () async {
    final path = await solofortePath();
    final seeded = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 65,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE downgrade_marker ('
            'id INTEGER PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.insert('downgrade_marker', {'id': 1, 'value': 'keep-me'});
          await db.execute('''
            CREATE TABLE ndvi_cache (
              id TEXT PRIMARY KEY,
              user_id TEXT NOT NULL DEFAULT 'u1',
              field_id TEXT NOT NULL,
              image_date TEXT NOT NULL,
              spectral_index TEXT NOT NULL DEFAULT 'ndvi',
              ndvi_min REAL NOT NULL DEFAULT 0,
              ndvi_max REAL NOT NULL DEFAULT 0,
                ndvi_mean REAL NOT NULL DEFAULT 0,
                image_url TEXT,
                local_path TEXT,
                source TEXT NOT NULL,
                fetched_at TEXT NOT NULL,
                sync_status INTEGER NOT NULL DEFAULT 0,
                cloud_coverage REAL,
                sentinel_degraded_reason TEXT,
                UNIQUE(user_id, field_id, image_date, spectral_index)
            )
          ''');
          await db.insert('ndvi_cache', {
            'id': 'f1_2026-01-01',
            'user_id': 'u1',
            'field_id': 'f1',
            'image_date': '2026-01-01',
            'spectral_index': 'ndvi',
            'source': 'sentinel',
            'fetched_at': '2026-01-01',
            'sync_status': 0,
          });
          await db.insert('ndvi_cache', {
            'id': 'f1_2026-01-01_ndre',
            'user_id': 'u1',
            'field_id': 'f1',
            'image_date': '2026-01-01',
            'spectral_index': 'ndre',
            'source': 'sentinel',
            'fetched_at': '2026-01-01',
            'sync_status': 0,
          });
        },
      ),
    );
    await seeded.close();

    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 64,
        onDowngrade: DatabaseHelper.onDatabaseDowngrade,
      ),
    );
    addTearDown(db.close);

    expect(await db.getVersion(), 64);
    expect(
      await DatabaseSchemaUtils.columnExists(db, 'ndvi_cache', 'spectral_index'),
      isFalse,
    );
    expect((await db.query('ndvi_cache')).length, 1);
    expect(await readMarker(), 'keep-me');
  });

  test('downgrade 64 → 63 ainda lança exceção', () async {
    await writeMarkerDatabase(version: 64);
    final path = await solofortePath();
    await expectLater(
      databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 63,
          onDowngrade: DatabaseHelper.onDatabaseDowngrade,
        ),
      ),
      throwsA(isA<DatabaseSchemaDowngradeException>()),
    );
  });

  test('onCreate de banco novo v64 não dispara onDowngrade', () async {
    final path = join(tempDir.path, 'fresh_v64.db');
    var onCreateCalled = false;

    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 64,
        onCreate: (db, version) async {
          onCreateCalled = true;
          expect(version, 64);
        },
        onDowngrade: DatabaseHelper.onDatabaseDowngrade,
      ),
    );
    addTearDown(db.close);

    expect(onCreateCalled, isTrue);
    expect(await db.getVersion(), 64);
  });

  test('upgrade de versão menor para 64 não dispara onDowngrade', () async {
    await writeMarkerDatabase(version: 63);
    final path = await solofortePath();

    var upgradeCalled = false;
    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 64,
        onUpgrade: (db, oldVersion, newVersion) async {
          upgradeCalled = true;
          expect(oldVersion, 63);
          expect(newVersion, 64);
        },
        onDowngrade: DatabaseHelper.onDatabaseDowngrade,
      ),
    );
    addTearDown(db.close);

    expect(upgradeCalled, isTrue);
    expect(await db.getVersion(), 64);
    final rows = await db.query(
      'downgrade_marker',
      where: 'id = ?',
      whereArgs: [1],
    );
    expect(rows.single['value'], 'keep-me');
  });

  test('DatabaseHelper onCreate v65 abre sem lançar downgrade', () async {
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), 65);

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='clients'",
    );
    expect(tables, isNotEmpty);
  });
}
