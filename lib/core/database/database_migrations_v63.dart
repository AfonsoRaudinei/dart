import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';
import 'database_schema_utils.dart';

/// Migração SQLite v63 — origem do cadastro compartilhado com outro consultor.
/// ADR-079.
class DatabaseMigrationsV63 {
  DatabaseMigrationsV63._();

  static const originTable = 'shared_consultant_cadastros';
  static const idMapTable = 'shared_consultant_cadastro_ids';

  static Future<void> migrateToV63(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $originTable (
        user_id TEXT NOT NULL,
        source_client_id TEXT NOT NULL,
        local_client_id TEXT NOT NULL,
        source_consultor_user_id TEXT NOT NULL,
        shared_by_name TEXT,
        link_id TEXT,
        notice_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        PRIMARY KEY (user_id, source_client_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $idMapTable (
        user_id TEXT NOT NULL,
        source_client_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        source_id TEXT NOT NULL,
        local_id TEXT NOT NULL,
        PRIMARY KEY (user_id, kind, source_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shared_consultant_cadastros_local '
      'ON $originTable(user_id, local_client_id)',
    );
    if (!await DatabaseSchemaUtils.columnExists(
      db,
      originTable,
      'notice_active',
    )) {
      await db.execute(
        'ALTER TABLE $originTable ADD COLUMN notice_active INTEGER NOT NULL DEFAULT 1',
      );
    }
    AppLogger.debug(
      'V63: origem do cadastro compartilhado entre consultores',
      tag: 'DB.Migration',
    );
  }
}
