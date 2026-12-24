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

    if (await DatabaseSchemaUtils.columnExists(
      db,
      ndviTable,
      'spectral_index',
    )) {
      AppLogger.debug(
        'V65: spectral_index já presente — ignorado',
        tag: 'DB.Migration',
      );
      return;
    }

    // Sobra de uma v65 anterior (upgrade → downgrade → upgrade): a tabela atual
    // é a mais nova, e com o backup no lugar o rename abaixo não aconteceria.
    if (await DatabaseSchemaUtils.tableExists(db, legacyBackup)) {
      AppLogger.warning(
        'V65: descartando backup antigo $legacyBackup',
        tag: 'DB.Migration',
      );
      await db.execute('DROP TABLE $legacyBackup');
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
          ${_spectralIndexFromId('id')},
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

    await dropLegacyBackupIfCopied(db);
    await _ensureIndexes(db);

    AppLogger.debug('V65: ndvi_cache com spectral_index', tag: 'DB.Migration');
  }

  /// Apaga o backup v64 só quando toda linha dele tem cópia em [ndviTable].
  /// Caso contrário a tabela fica e o total sem cópia vai para o log.
  ///
  /// Idempotente e sem mudar a versão do schema: também roda no boot para os
  /// aparelhos que migraram para a v65 e ficaram com o backup.
  static Future<void> dropLegacyBackupIfCopied(Database db) async {
    if (!await DatabaseSchemaUtils.tableExists(db, legacyBackup)) return;
    if (!await DatabaseSchemaUtils.columnExists(
      db,
      ndviTable,
      'spectral_index',
    )) {
      return;
    }

    final missing = Sqflite.firstIntValue(
      await db.rawQuery('''
        SELECT COUNT(*) FROM $legacyBackup AS old
        WHERE NOT EXISTS (
          SELECT 1 FROM $ndviTable AS new
          WHERE new.user_id = old.user_id
            AND new.field_id = old.field_id
            AND new.image_date = old.image_date
            AND new.spectral_index = ${_spectralIndexFromId('old.id')}
        )
      '''),
    );

    if (missing == 0) {
      await db.execute('DROP TABLE $legacyBackup');
    } else {
      AppLogger.warning(
        'V65: $missing linha(s) de $legacyBackup sem cópia — tabela mantida',
        tag: 'DB.Migration',
      );
    }
    await _ensureIndexes(db);
  }

  static String _spectralIndexFromId(String id) =>
      '''
          CASE
            WHEN $id LIKE '%_ndre' OR $id LIKE '%_idx_ndre' THEN 'ndre'
            WHEN $id LIKE '%_ndmi' OR $id LIKE '%_idx_ndmi' THEN 'ndmi'
            ELSE 'ndvi'
          END''';

  /// O índice mantém o nome quando a tabela é renomeada: enquanto o backup
  /// existir com ele, `CREATE INDEX IF NOT EXISTS` não cria nada na tabela nova.
  static Future<void> _ensureIndexes(Database db) async {
    final onBackup = await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type = 'index' "
      "AND name = 'idx_ndvi_cache_field' AND tbl_name != ?",
      [ndviTable],
    );
    if (onBackup.isNotEmpty) {
      await db.execute('DROP INDEX idx_ndvi_cache_field');
    }
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ndvi_cache_field ON $ndviTable(field_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ndvi_cache_spectral '
      'ON $ndviTable(field_id, spectral_index)',
    );
  }

  /// Downgrade v65 → v64: mantém só linhas NDVI; descarta NDRE/NDMI.
  static Future<void> migrateDownFromV65(Database db) async {
    if (!await DatabaseSchemaUtils.tableExists(db, ndviTable)) return;
    if (!await DatabaseSchemaUtils.columnExists(
      db,
      ndviTable,
      'spectral_index',
    )) {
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
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ndvi_cache_field ON $ndviTable(field_id)',
    );

    AppLogger.debug(
      'V65 downgrade: ndvi_cache v64 restaurado',
      tag: 'DB.Migration',
    );
  }
}
