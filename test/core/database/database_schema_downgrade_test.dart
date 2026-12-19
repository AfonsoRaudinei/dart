import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_schema_downgrade_exception.dart';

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

  test(
    'downgrade 65 → 64 lança DatabaseSchemaDowngradeException e preserva o arquivo',
    () async {
      await writeMarkerDatabase(version: 65);

      await expectLater(
        DatabaseHelper.instance.database,
        throwsA(
          isA<DatabaseSchemaDowngradeException>()
              .having((e) => e.oldVersion, 'oldVersion', 65)
              .having((e) => e.newVersion, 'newVersion', 64),
        ),
      );

      expect(await File(await solofortePath()).exists(), isTrue);
      expect(await readMarker(), 'keep-me');
    },
  );

  test(
    'mesmo callback de produção recusa downgrade e mantém a linha marcadora',
    () async {
      await writeMarkerDatabase(version: 65);
      final path = await solofortePath();

      await expectLater(
        databaseFactory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 64,
            onDowngrade: DatabaseHelper.onDatabaseDowngrade,
          ),
        ),
        throwsA(
          isA<DatabaseSchemaDowngradeException>()
              .having((e) => e.oldVersion, 'oldVersion', 65)
              .having((e) => e.newVersion, 'newVersion', 64),
        ),
      );

      expect(await readMarker(), 'keep-me');
    },
  );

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

  test('DatabaseHelper onCreate v64 abre sem lançar downgrade', () async {
    // Último teste do arquivo: o singleton não tem reset; um open
    // bem-sucedido cacheia a conexão para o resto do isolate.
    final db = await DatabaseHelper.instance.database;
    expect(await db.getVersion(), 64);

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='clients'",
    );
    expect(tables, isNotEmpty);
  });
}
