import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/database/database_migrations_v61.dart';
import 'package:soloforte_app/core/database/database_schema_utils.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('v61 acrescenta identity_json e pode rodar de novo', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    await db.execute('''
      CREATE TABLE producer_client_links (
        id TEXT PRIMARY KEY
      )
    ''');

    await DatabaseMigrationsV61.migrateToV61(db);
    await DatabaseMigrationsV61.migrateToV61(db);

    expect(
      await DatabaseSchemaUtils.columnExists(
        db,
        'producer_client_links',
        'identity_json',
      ),
      isTrue,
    );
  });
}
