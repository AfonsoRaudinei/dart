import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';

/// Migração SQLite v60 — confirmações do manejo da soja. ADR-068.
class DatabaseMigrationsV60 {
  DatabaseMigrationsV60._();

  static Future<void> migrateToV60(Database db) async {
    // `local_user_id`: o mesmo aparelho pode ter usado as duas contas.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS soy_manejo_confirmations (
        id TEXT NOT NULL,
        local_user_id TEXT NOT NULL,
        drawing_id TEXT NOT NULL,
        cycle_key TEXT NOT NULL,
        stage TEXT NOT NULL,
        done INTEGER NOT NULL,
        done_date TEXT,
        reason TEXT,
        answered_by TEXT NOT NULL,
        answered_by_name TEXT NOT NULL DEFAULT '',
        answered_by_role TEXT NOT NULL DEFAULT '',
        answered_at TEXT NOT NULL,
        sync_status TEXT NOT NULL,
        PRIMARY KEY (id, local_user_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_soy_manejo_confirmations_sync '
      'ON soy_manejo_confirmations(local_user_id, sync_status)',
    );
    AppLogger.debug(
      'V60: tabela soy_manejo_confirmations criada',
      tag: 'DB.Migration',
    );
  }
}
