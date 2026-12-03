import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_identity.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('sair apaga só a cópia vinc_ daquele cliente', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(db.close);
    await db.execute('''
      CREATE TABLE drawings (
        id TEXT PRIMARY KEY,
        subtipo TEXT,
        cliente_id TEXT
      )
    ''');
    await db.insert('drawings', {
      'id': 'vinc_talhao',
      'subtipo': 'vinculo_leitura',
      'cliente_id': 'cliente-1',
    });
    await db.insert('drawings', {
      'id': 'vinc_talhao__parte_2',
      'subtipo': 'vinculo_leitura',
      'cliente_id': null,
    });
    await db.insert('drawings', {
      'id': 'talhao-do-dono',
      'subtipo': null,
      'cliente_id': 'cliente-1',
    });
    await db.insert('drawings', {
      'id': 'vinc_outro',
      'subtipo': 'vinculo_leitura',
      'cliente_id': 'cliente-2',
    });

    await ProducerLinkIdentity.deleteLinkedMirrorRows(db, 'cliente-1');

    final left = await db.query('drawings', columns: ['id'], orderBy: 'id');
    expect(left.map((row) => row['id']), ['talhao-do-dono', 'vinc_outro']);
  });
}
