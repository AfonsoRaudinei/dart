import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/database/database_schema_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('migrateToV59 cria as tabelas de estoque', () async {
    databaseFactory = databaseFactoryFfi;
    final db = await openDatabase(inMemoryDatabasePath, version: 1);
    expect(await DatabaseSchemaUtils.tableExists(db, 'estoque_itens'), isFalse);

    await DatabaseHelper.instance.runMigrationsForTesting(db, 58, 59);

    expect(await DatabaseSchemaUtils.tableExists(db, 'estoque_itens'), isTrue);
    expect(
      await DatabaseSchemaUtils.tableExists(db, 'estoque_movimentos'),
      isTrue,
    );
    expect(
      await DatabaseSchemaUtils.columnExists(db, 'estoque_itens', 'user_id'),
      isTrue,
    );
    expect(
      await DatabaseSchemaUtils.columnExists(
        db,
        'estoque_movimentos',
        'sync_status',
      ),
      isTrue,
    );
    await db.close();
  });
}
