import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';

/// Migração SQLite v62 — plantio informado pelo produtor no talhão do
/// consultor. ADR-074.
class DatabaseMigrationsV62 {
  DatabaseMigrationsV62._();

  static Future<void> migrateToV62(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS producer_field_plantings (
        user_id TEXT NOT NULL,
        field_id TEXT NOT NULL,
        data_plantio TEXT,
        cultivar TEXT,
        ciclo_dias INTEGER,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL,
        PRIMARY KEY (user_id, field_id)
      )
    ''');
    AppLogger.debug(
      'V62: tabela producer_field_plantings criada',
      tag: 'DB.Migration',
    );
  }
}
