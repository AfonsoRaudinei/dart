import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_client_read.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  Future<List<dynamic>> contato() async => ['contato'];

  test('consultor usa a identificação e não pede o contato', () async {
    var pediuContato = false;
    final rows = await readSharedThenLinkedRows(
      viaSharedRpc: () async => ['identificacao'],
      viaLinked: () {
        pediuContato = true;
        return contato();
      },
    );

    expect(rows, ['identificacao']);
    expect(pediuContato, isFalse);
  });

  test('produtor recebe vazio e segue no contato', () async {
    final rows = await readSharedThenLinkedRows(
      viaSharedRpc: () async => <dynamic>[],
      viaLinked: contato,
    );

    expect(rows, ['contato']);
  });

  test('sem a função no servidor segue no contato', () async {
    final rows = await readSharedThenLinkedRows(
      viaSharedRpc: () async =>
          throw const PostgrestException(message: 'x', code: 'PGRST202'),
      viaLinked: contato,
    );

    expect(rows, ['contato']);
  });

  test('outro erro sobe para o cache local', () {
    expect(
      readSharedThenLinkedRows(
        viaSharedRpc: () async =>
            throw const PostgrestException(message: 'x', code: '42501'),
        viaLinked: contato,
      ),
      throwsA(isA<PostgrestException>()),
    );
  });
}
