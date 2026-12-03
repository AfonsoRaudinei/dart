import 'package:sqflite/sqflite.dart';

import '../utils/app_logger.dart';
import 'database_schema_utils.dart';

/// Migração SQLite v61 — retrato do produtor compartilhado no cache do vínculo.
///
/// O nome não mora na tabela `clients` de quem recebeu (ADR-071). Sem esta
/// coluna, uma falha de rede troca o nome real por "Produtor".
class DatabaseMigrationsV61 {
  DatabaseMigrationsV61._();

  static Future<void> migrateToV61(Database db) async {
    if (!await DatabaseSchemaUtils.tableExists(db, 'producer_client_links')) {
      AppLogger.debug(
        'V61: tabela producer_client_links ausente — ignorado',
        tag: 'DB.Migration',
      );
      return;
    }
    if (!await DatabaseSchemaUtils.columnExists(
      db,
      'producer_client_links',
      'identity_json',
    )) {
      await db.execute(
        'ALTER TABLE producer_client_links ADD COLUMN identity_json TEXT',
      );
    }
    AppLogger.debug(
      'V61: producer_client_links.identity_json',
      tag: 'DB.Migration',
    );
  }
}
