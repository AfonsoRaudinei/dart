import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';
import 'database_schema_utils.dart';

/// Migração SQLite v65 — `spectral_index` em `ndvi_cache` (NDVI / NDRE / NDMI).
class DatabaseMigrationsV65 {
  DatabaseMigrationsV65._();

  static const ndviTable = 'ndvi_cache';
  static const legacyBackup = 'ndvi_cache_v64_legacy';

  static Future<void> migrateToV65(Database db) async {
    if (!await DatabaseSchemaUtils.tableExists(db, ndviTable)) {
      AppLogger.debug(
        'V65: tabela ndvi_cache ausente — ignorado',
        tag: 'DB.Migration',
      );
      return;
    }

    if (await DatabaseSchemaUtils.columnExists(db, ndviTable, 'spectral_index')) {
      AppLogger.debug(
        'V65: spectral_index já presente — ignorado',
        tag: 'DB.Migration',
      );
      return;
    }

    await DatabaseSchemaUtils.renameTableIfExists(db, ndviTable, legacyBackup);

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $ndviTable (
        id           TEXT PRIMARY KEY,
        user_id      TEXT NOT NULL DEFAULT '',
        field_id     TEXT NOT NULL,
        image_date   TEXT NOT NULL,
        spectral_index TEXT NOT NULL DEFAULT 'ndvi',
        ndvi_min     REAL NOT NULL DEFAULT 0.0,
        ndvi_max     REAL NOT NULL DEFAULT 0.0,
        ndvi_mean    REAL NOT NULL DEFAULT 0.0,
        image_url    TEXT,
        local_path   TEXT,
        source       TEXT NOT NULL,
        fetched_at   TEXT NOT NULL,
        sync_status  INTEGER NOT NULL DEFAULT 0,
        cloud_coverage REAL,
        sentinel_degraded_reason TEXT,
        UNIQUE(user_id, field_id, image_date, spectral_index)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ndvi_cache_field ON $ndviTable(field_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ndvi_cache_spectral '
      'ON $ndviTable(field_id, spectral_index)',
    );

    if (await DatabaseSchemaUtils.tableExists(db, legacyBackup)) {
      await db.execute('''
        INSERT OR IGNORE INTO $ndviTable (
          id,
          user_id,
          field_id,
          image_date,
          spectral_index,
          ndvi_min,
          ndvi_max,
          ndvi_mean,
          image_url,
          local_path,
          source,
          fetched_at,
          sync_status,
          cloud_coverage,
          sentinel_degraded_reason
        )
        SELECT
          CASE
            WHEN id LIKE '%_ndre' OR id LIKE '%_idx_ndre' THEN
              field_id || '_' || substr(image_date, 1, 10) || '_ndre'
            WHEN id LIKE '%_ndmi' OR id LIKE '%_idx_ndmi' THEN
              field_id || '_' || substr(image_date, 1, 10) || '_ndmi'
            ELSE id
          END,
          user_id,
          field_id,
          image_date,
          CASE
            WHEN id LIKE '%_ndre' OR id LIKE '%_idx_ndre' THEN 'ndre'
            WHEN id LIKE '%_ndmi' OR id LIKE '%_idx_ndmi' THEN 'ndmi'
            ELSE 'ndvi'
          END,
          ndvi_min,
          ndvi_max,
          ndvi_mean,
          image_url,
          local_path,
          source,
          fetched_at,
          sync_status,
          cloud_coverage,
          sentinel_degraded_reason
        FROM $legacyBackup
      ''');
    }

    AppLogger.debug('V65: ndvi_cache com spectral_index', tag: 'DB.Migration');
  }

  /// Downgrade v65 → v64: mantém só linhas NDVI; descarta NDRE/NDMI.
  static Future<void> migrateDownFromV65(Database db) async {
    if (!await DatabaseSchemaUtils.tableExists(db, ndviTable)) return;
    if (!await DatabaseSchemaUtils.columnExists(db, ndviTable, 'spectral_index')) {
      return;
    }

    await DatabaseSchemaUtils.renameTableIfExists(
      db,
      ndviTable,
      '${ndviTable}_v65_legacy',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $ndviTable (
        id           TEXT PRIMARY KEY,
        user_id      TEXT NOT NULL DEFAULT '',
        field_id     TEXT NOT NULL,
        image_date   TEXT NOT NULL,
        ndvi_min     REAL NOT NULL DEFAULT 0.0,
        ndvi_max     REAL NOT NULL DEFAULT 0.0,
        ndvi_mean    REAL NOT NULL DEFAULT 0.0,
        image_url    TEXT,
        local_path   TEXT,
        source       TEXT NOT NULL,
        fetched_at   TEXT NOT NULL,
        sync_status  INTEGER NOT NULL DEFAULT 0,
        cloud_coverage REAL,
        sentinel_degraded_reason TEXT,
        UNIQUE(field_id, image_date)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ndvi_cache_field ON $ndviTable(field_id)',
    );

    final legacy = '${ndviTable}_v65_legacy';
    if (await DatabaseSchemaUtils.tableExists(db, legacy)) {
      await db.execute('''
        INSERT OR IGNORE INTO $ndviTable (
          id,
          user_id,
          field_id,
          image_date,
          ndvi_min,
          ndvi_max,
          ndvi_mean,
          image_url,
          local_path,
          source,
          fetched_at,
          sync_status,
          cloud_coverage,
          sentinel_degraded_reason
        )
        SELECT
          id,
          user_id,
          field_id,
          image_date,
          ndvi_min,
          ndvi_max,
          ndvi_mean,
          image_url,
          local_path,
          source,
          fetched_at,
          sync_status,
          cloud_coverage,
          sentinel_degraded_reason
        FROM $legacy
        WHERE spectral_index = 'ndvi'
      ''');
      await db.execute('DROP TABLE IF EXISTS $legacy');
    }

    AppLogger.debug(
      'V65 downgrade: ndvi_cache v64 restaurado',
      tag: 'DB.Migration',
    );
  }
}