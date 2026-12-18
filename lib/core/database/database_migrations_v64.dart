import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';
import 'database_schema_utils.dart';

/// Migração SQLite v64 — `group_id` em `occurrences` (histórico no mesmo pin).
class DatabaseMigrationsV64 {
  DatabaseMigrationsV64._();

  static Future<void> migrateToV64(Database db) async {
    if (!await DatabaseSchemaUtils.tableExists(db, 'occurrences')) {
      AppLogger.debug(
        'V64: tabela occurrences ausente — ignorado',
        tag: 'DB.Migration',
      );
      return;
    }

    if (!await DatabaseSchemaUtils.columnExists(db, 'occurrences', 'group_id')) {
      await db.execute('ALTER TABLE occurrences ADD COLUMN group_id TEXT');
    }

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_occurrences_group_id '
      'ON occurrences(group_id)',
    );
    AppLogger.debug('V64: group_id em occurrences', tag: 'DB.Migration');
  }
}