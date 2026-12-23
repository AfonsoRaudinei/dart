import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_migrations_v65.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_cache_row.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory tempDir;

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('ndvi_spectral_v65');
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
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  setUp(LocalSessionIdentity.resetForTesting);

  const fieldId = 'talhao-1';
  const dateKey = '2026-06-15';
  final imageDate = DateTime.utc(2026, 6, 15);

  NdviImage row(NdviSpectralIndex index, double mean, {String? localPath}) {
    return NdviImage(
      id: ndviCacheRowId(fieldId, dateKey, index),
      fieldId: fieldId,
      imageDate: imageDate,
      spectralIndex: index,
      ndviMin: 0.1,
      ndviMax: 0.8,
      ndviMean: mean,
      source: 'sentinel',
      fetchedAt: DateTime.utc(2026, 6, 15, 18),
      syncStatus: 0,
      localPath: localPath,
    );
  }

  test('migração v65 preserva linha NDVI legada', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    await db.execute('''
      CREATE TABLE ndvi_cache (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL DEFAULT 'u1',
        field_id TEXT NOT NULL,
        image_date TEXT NOT NULL,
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
        UNIQUE(field_id, image_date)
      )
    ''');
    await db.insert('ndvi_cache', {
      'id': '${fieldId}_$dateKey',
      'field_id': fieldId,
      'image_date': dateKey,
      'ndvi_mean': 0.42,
      'source': 'sentinel',
      'fetched_at': '2026-01-01',
      'sync_status': 0,
    });
    await DatabaseMigrationsV65.migrateToV65(db);
    final rows = await db.query('ndvi_cache');
    expect(rows.single['spectral_index'], 'ndvi');
    expect((rows.single['ndvi_mean'] as num).toDouble(), 0.42);
  });

  test('NDVI, NDRE e re-gravação NDVI coexistem na mesma data', () async {
    final db = await DatabaseHelper.instance.database;
    addTearDown(() async {
      LocalSessionIdentity.resetForTesting();
      await db.delete('ndvi_cache');
    });
    final datasource = NdviLocalDatasource();
    LocalSessionIdentity.remember('user-coexist');
    await datasource.save(row(NdviSpectralIndex.ndvi, 0.40));
    await datasource.save(row(NdviSpectralIndex.ndre, 0.55));
    await datasource.save(row(NdviSpectralIndex.ndmi, 0.48));
    await datasource.save(
      row(NdviSpectralIndex.ndvi, 0.41, localPath: 'offline.png'),
    );
    expect(await datasource.getAll(fieldId), hasLength(3));
    final ndvi = await datasource.getByFieldIdAndDate(
      fieldId,
      dateKey,
      spectralIndex: NdviSpectralIndex.ndvi,
    );
    expect(ndvi?.ndviMean, 0.41);
  });

  test('retarget preserva NDRE e NDVI', () async {
    final db = await DatabaseHelper.instance.database;
    addTearDown(() async {
      LocalSessionIdentity.resetForTesting();
      await db.delete('ndvi_cache');
    });
    const from = 'from-field';
    const to = 'to-field';
    final datasource = NdviLocalDatasource();
    LocalSessionIdentity.remember('user-retarget');
    await datasource.save(row(NdviSpectralIndex.ndvi, 0.3).copyField(from));
    await datasource.save(row(NdviSpectralIndex.ndre, 0.6).copyField(from));
    await datasource.retargetFieldId(from, to);
    expect((await datasource.getAll(to)).length, 2);
    expect(await datasource.getAll(from), isEmpty);
  });
}

extension on NdviImage {
  NdviImage copyField(String fieldId) {
    return NdviImage(
      id: ndviCacheRowId(fieldId, ndviImageDateKey(imageDate), spectralIndex),
      fieldId: fieldId,
      imageDate: imageDate,
      spectralIndex: spectralIndex,
      ndviMin: ndviMin,
      ndviMax: ndviMax,
      ndviMean: ndviMean,
      source: source,
      fetchedAt: fetchedAt,
      syncStatus: syncStatus,
      localPath: localPath,
    );
  }
}
