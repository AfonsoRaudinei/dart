import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';

/// Migração SQLite v59 — itens e movimentos de estoque. ADR-067.
class DatabaseMigrationsV59 {
  DatabaseMigrationsV59._();

  static Future<void> migrateToV59(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS estoque_itens (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        nome TEXT NOT NULL,
        tipo TEXT NOT NULL,
        unidade TEXT NOT NULL,
        validade TEXT,
        indicacao TEXT,
        dose TEXT,
        valor_unitario REAL,
        observacao TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_estoque_itens_user
        ON estoque_itens(user_id, deleted_at)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS estoque_movimentos (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        direcao TEXT NOT NULL,
        quantidade REAL NOT NULL,
        data TEXT NOT NULL,
        valor_total REAL,
        observacao TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        sync_status TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_estoque_movimentos_item
        ON estoque_movimentos(user_id, item_id, deleted_at)
    ''');
    AppLogger.debug(
      'V59: tabelas estoque_itens e estoque_movimentos criadas',
      tag: 'DB.Migration',
    );
  }
}
