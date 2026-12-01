import 'estoque_direcao.dart';
import 'estoque_movimento.dart';

class EstoqueSaldo {
  EstoqueSaldo._();

  static const epsilon = 0.0000001;

  static double calcular(Iterable<EstoqueMovimento> movimentos) {
    var saldo = 0.0;
    for (final movimento in movimentos) {
      if (movimento.deletedAt != null) continue;
      final quantidade = movimento.quantidade;
      saldo += movimento.direcao == EstoqueDirecao.entrada
          ? quantidade
          : -quantidade;
    }
    if (saldo.abs() < epsilon) return 0;
    return saldo;
  }

  static void exigirQuantidade(double quantidade) {
    if (quantidade.isNaN || quantidade <= 0) {
      throw EstoqueRegraException('Digite uma quantidade maior que zero.');
    }
  }

  static void exigirSaida({required double saldo, required double quantidade}) {
    exigirQuantidade(quantidade);
    if (quantidade > saldo + epsilon) {
      throw EstoqueRegraException(
        'A saída é maior que o saldo. Digite uma quantidade menor.',
      );
    }
  }

  static double? valorTotal({
    required double? valorUnitario,
    required double quantidade,
  }) {
    if (valorUnitario == null) return null;
    return quantidade * valorUnitario;
  }
}
