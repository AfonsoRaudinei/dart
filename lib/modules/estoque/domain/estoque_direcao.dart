enum EstoqueDirecao {
  entrada,
  saida;

  String get dbValue => name;

  static EstoqueDirecao fromDb(String? value) {
    return switch (value) {
      'entrada' => EstoqueDirecao.entrada,
      'saida' => EstoqueDirecao.saida,
      _ => throw EstoqueRegraException('Direção de movimento desconhecida.'),
    };
  }
}

class EstoqueRegraException implements Exception {
  EstoqueRegraException(this.message);

  final String message;

  @override
  String toString() => message;
}
