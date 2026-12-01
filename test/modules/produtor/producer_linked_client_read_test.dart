import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_client_read.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const read = readLinkedClientRows;
  final row = {'id': 'c1', 'nome': 'Cliente'};

  test('usa a função do servidor sem tocar na tabela', () async {
    var tableReads = 0;
    final rows = await read(
      viaRpc: () async => [row],
      viaColumns: () async {
        tableReads++;
        return const [];
      },
    );

    expect(rows, [row]);
    expect(tableReads, 0);
  });

  test('sem a função no servidor, lê as colunas permitidas', () async {
    final rows = await read(
      viaRpc: () async => throw const PostgrestException(
        message: 'function not found',
        code: 'PGRST202',
      ),
      viaColumns: () async => [row],
    );

    expect(rows, [row]);
  });

  test('outro erro sobe e não vira leitura direta', () async {
    var tableReads = 0;
    await expectLater(
      read(
        viaRpc: () async => throw const PostgrestException(
          message: 'permission denied',
          code: '42501',
        ),
        viaColumns: () async {
          tableReads++;
          return const [];
        },
      ),
      throwsA(isA<PostgrestException>()),
    );
    expect(tableReads, 0);
  });

  test('a lista de colunas não inclui dados internos do consultor', () {
    const columns = linkedClientColumns;
    expect(columns, isNot(contains('perfil')));
    expect(columns, isNot(contains('observac')));
    expect(columns, isNot(contains('*')));
  });
}
