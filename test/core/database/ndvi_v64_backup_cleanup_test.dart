import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/database/database_migrations_v65.dart';
import 'package:soloforte_app/core/database/database_schema_utils.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'ndvi_cache_v64_fixture.dart';

void main() {
  sqfliteFfiInit();
  late Database db;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await createNdviCacheV64(db);
    for (final row in ndviV64Rows) {
      await db.insert('ndvi_cache', row);
    }
  });

  tearDown(() => db.close());

  Future<bool> hasBackup() =>
      DatabaseSchemaUtils.tableExists(db, DatabaseMigrationsV65.legacyBackup);

  /// Estado que os IPAs 406/407 deixaram: backup com o índice antigo.
  Future<void> leaveBackupAsBuild406() async {
    await DatabaseMigrationsV65.migrateToV65(db);
    await db.execute('DROP INDEX idx_ndvi_cache_field');
    await db.execute(
      'CREATE TABLE ${DatabaseMigrationsV65.legacyBackup} AS '
      'SELECT id, user_id, field_id, image_date FROM ndvi_cache',
    );
    await db.execute(
      'CREATE INDEX idx_ndvi_cache_field '
      'ON ${DatabaseMigrationsV65.legacyBackup}(field_id)',
    );
  }

  test('aparelho já na v65: apaga o backup e recria o índice', () async {
    await leaveBackupAsBuild406();

    await DatabaseMigrationsV65.dropLegacyBackupIfCopied(db);
    await DatabaseMigrationsV65.dropLegacyBackupIfCopied(db);

    expect(await hasBackup(), isFalse);
    expect(await ndviIndexes(db), [
      'idx_ndvi_cache_field',
      'idx_ndvi_cache_spectral',
    ]);
    expect(await db.query('ndvi_cache'), hasLength(3));
  });

  test('linha sem cópia mantém o backup', () async {
    await leaveBackupAsBuild406();
    await db.delete('ndvi_cache', where: "spectral_index = 'ndre'");

    await DatabaseMigrationsV65.dropLegacyBackupIfCopied(db);

    expect(await hasBackup(), isTrue);
    expect(await ndviIndexes(db), contains('idx_ndvi_cache_field'));
  });

  test('upgrade de novo após downgrade não esbarra no backup antigo', () async {
    await leaveBackupAsBuild406();
    await DatabaseMigrationsV65.migrateDownFromV65(db);

    await DatabaseMigrationsV65.migrateToV65(db);

    expect(await hasBackup(), isFalse);
    expect(await db.query('ndvi_cache'), hasLength(1));
    expect(await ndviIndexes(db), [
      'idx_ndvi_cache_field',
      'idx_ndvi_cache_spectral',
    ]);
  });
}
