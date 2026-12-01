import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';

/// Migração SQLite v58 — parâmetros de manejo da soja por fazenda. ADR-066.
class DatabaseMigrationsV58 {
  DatabaseMigrationsV58._();

  static Future<void> migrateToV58(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS farm_soy_manejo_params (
        id TEXT PRIMARY KEY,
        farm_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        emergencia_dias INTEGER NOT NULL DEFAULT 5,
        pos_emergente_dias INTEGER NOT NULL DEFAULT 25,
        fung_primeiro_dias INTEGER NOT NULL DEFAULT 5,
        fung_intervalo_dias INTEGER NOT NULL DEFAULT 15,
        colheita_antecipacao_dias INTEGER NOT NULL DEFAULT 5,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL,
        UNIQUE(user_id, farm_id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_farm_soy_manejo_params_sync '
      'ON farm_soy_manejo_params(sync_status)',
    );
    AppLogger.debug(
      'V58: tabela farm_soy_manejo_params criada',
      tag: 'DB.Migration',
    );
  }
}