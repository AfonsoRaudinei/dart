import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_identity.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  const sessionUser = 'producer-a';

  Future<Database> openDrawingsDb() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    await db.execute('''
      CREATE TABLE drawings (
        id TEXT PRIMARY KEY,
        subtipo TEXT,
        cliente_id TEXT,
        user_id TEXT
      )
    ''');
    return db;
  }

  test('sair apaga só a cópia vinc_ daquele cliente', () async {
    final db = await openDrawingsDb();
    await db.insert('drawings', {
      'id': 'vinc_talhao',
      'subtipo': 'vinculo_leitura',
      'cliente_id': 'cliente-1',
      'user_id': sessionUser,
    });
    await db.insert('drawings', {
      'id': 'vinc_talhao__parte_2',
      'subtipo': 'vinculo_leitura',
      'cliente_id': null,
      'user_id': sessionUser,
    });
    await db.insert('drawings', {
      'id': 'talhao-do-dono',
      'subtipo': null,
      'cliente_id': 'cliente-1',
      'user_id': 'consultor-1',
    });
    await db.insert('drawings', {
      'id': 'vinc_outro',
      'subtipo': 'vinculo_leitura',
      'cliente_id': 'cliente-2',
      'user_id': sessionUser,
    });

    await ProducerLinkIdentity.deleteLinkedMirrorRows(
      db,
      'cliente-1',
      sessionUser,
    );

    final left = await db.query('drawings', columns: ['id'], orderBy: 'id');
    expect(left.map((row) => row['id']), ['talhao-do-dono', 'vinc_outro']);
  });

  test('mesmo cliente_id, outro user_id — cópia vinc_ permanece', () async {
    final db = await openDrawingsDb();
    await db.insert('drawings', {
      'id': 'vinc_talhao',
      'subtipo': 'vinculo_leitura',
      'cliente_id': 'cliente-1',
      'user_id': sessionUser,
    });
    await db.insert('drawings', {
      'id': 'vinc_talhao_outra_conta',
      'subtipo': 'vinculo_leitura',
      'cliente_id': 'cliente-1',
      'user_id': 'producer-b',
    });

    await ProducerLinkIdentity.deleteLinkedMirrorRows(
      db,
      'cliente-1',
      sessionUser,
    );

    final left = await db.query('drawings', columns: ['id'], orderBy: 'id');
    expect(left.map((row) => row['id']), ['vinc_talhao_outra_conta']);
  });
}