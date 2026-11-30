import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/services/sync_status_contract.dart';
import 'package:soloforte_app/modules/estoque/domain/estoque_direcao.dart';
import 'package:soloforte_app/modules/estoque/domain/estoque_movimento.dart';
import 'package:soloforte_app/modules/estoque/domain/estoque_saldo.dart';

void main() {
  EstoqueMovimento movimento({
    required String id,
    required EstoqueDirecao direcao,
    required double quantidade,
    DateTime? deletedAt,
  }) {
    final agora = DateTime.utc(2026, 11, 30);
    return EstoqueMovimento(
      id: id,
      userId: 'user',
      itemId: 'item',
      direcao: direcao,
      quantidade: quantidade,
      data: agora,
      valorTotal: null,
      observacao: null,
      createdAt: agora,
      updatedAt: agora,
      deletedAt: deletedAt,
      syncStatus: SyncStatusContract.pendingSync,
    );
  }

  test('saldo é entrada menos saída e ignora excluído', () {
    final saldo = EstoqueSaldo.calcular([
      movimento(id: '1', direcao: EstoqueDirecao.entrada, quantidade: 10),
      movimento(id: '2', direcao: EstoqueDirecao.saida, quantidade: 4),
      movimento(
        id: '3',
        direcao: EstoqueDirecao.entrada,
        quantidade: 100,
        deletedAt: DateTime.utc(2026, 11, 1),
      ),
    ]);

    expect(saldo, 6);
  });

  test('saída maior que o saldo é rejeitada', () {
    expect(
      () => EstoqueSaldo.exigirSaida(saldo: 6, quantidade: 7),
      throwsA(
        isA<EstoqueRegraException>().having(
          (erro) => erro.message,
          'message',
          'A saída é maior que o saldo. Digite uma quantidade menor.',
        ),
      ),
    );
  });

  test('quantidade zero é rejeitada', () {
    expect(
      () => EstoqueSaldo.exigirQuantidade(0),
      throwsA(isA<EstoqueRegraException>()),
    );
  });

  test('valor total congela o preço unitário informado', () {
    expect(EstoqueSaldo.valorTotal(valorUnitario: 12.5, quantidade: 2), 25);
    expect(EstoqueSaldo.valorTotal(valorUnitario: null, quantidade: 2), isNull);
  });
}
