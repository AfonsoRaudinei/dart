import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_migrations_v63.dart';
import 'package:soloforte_app/core/database/database_schema_utils.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('v63 cria as tabelas de origem e pode rodar de novo', () async {
    databaseFactory = databaseFactoryFfi;
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);

    await DatabaseMigrationsV63.migrateToV63(db);
    await DatabaseMigrationsV63.migrateToV63(db);

    expect(
      await DatabaseSchemaUtils.tableExists(
        db,
        DatabaseMigrationsV63.originTable,
      ),
      isTrue,
    );
    expect(
      await DatabaseSchemaUtils.tableExists(
        db,
        DatabaseMigrationsV63.idMapTable,
      ),
      isTrue,
    );
    expect(
      await DatabaseSchemaUtils.columnExists(
        db,
        DatabaseMigrationsV63.originTable,
        'notice_active',
      ),
      isTrue,
    );
  });

  test('instalação limpa passa pelas migrações até v63', () async {
    databaseFactory = databaseFactoryFfi;
    final db = await openDatabase(inMemoryDatabasePath, version: 1);
    addTearDown(db.close);

    await DatabaseHelper.instance.runMigrationsForTesting(db, 0, 63);

    expect(
      await DatabaseSchemaUtils.tableExists(
        db,
        DatabaseMigrationsV63.originTable,
      ),
      isTrue,
    );
    expect(await DatabaseSchemaUtils.tableExists(db, 'clients'), isTrue);
  });
}
