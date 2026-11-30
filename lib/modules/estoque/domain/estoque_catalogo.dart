/// Ponto de partida da UI. O valor gravado é texto livre do produtor.
class EstoqueCatalogo {
  EstoqueCatalogo._();

  static const sementesTipos = [
    'Herbicida',
    'Fungicida',
    'Inseticida',
    'Fertilizante',
  ];

  static const sementesUnidades = ['L', 'kg', 'un'];

  /// Sementes primeiro, depois o que o produtor já criou.
  ///
  /// A comparação ignora maiúsculas. O texto exibido é o primeiro que chegou.
  static List<String> unir(Iterable<String> usados, List<String> sementes) {
    final porChave = <String, String>{};
    void adicionar(String bruto) {
      final limpo = bruto.trim();
      if (limpo.isEmpty) return;
      porChave.putIfAbsent(limpo.toLowerCase(), () => limpo);
    }

    for (final semente in sementes) {
      adicionar(semente);
    }
    final extras = <String>[];
    for (final usado in usados) {
      final limpo = usado.trim();
      if (limpo.isEmpty) continue;
      final chave = limpo.toLowerCase();
      if (porChave.containsKey(chave)) continue;
      porChave[chave] = limpo;
      extras.add(limpo);
    }
    extras.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [
      for (final semente in sementes)
        if (porChave.containsKey(semente.trim().toLowerCase()))
          porChave[semente.trim().toLowerCase()]!,
      ...extras,
    ];
  }

  static bool contem(Iterable<String> opcoes, String valor) {
    final chave = valor.trim().toLowerCase();
    if (chave.isEmpty) return false;
    return opcoes.any((opcao) => opcao.trim().toLowerCase() == chave);
  }
}

class EstoqueGrupo<T> {
  const EstoqueGrupo({required this.tipo, required this.itens});

  final String tipo;
  final List<T> itens;
}

/// Agrupa pela categoria, sem distinção de maiúsculas.
/// A ordem é a da primeira ocorrência. O rótulo é o texto dessa ocorrência.
List<EstoqueGrupo<T>> agruparEstoquePorTipo<T>(
  Iterable<T> itens,
  String Function(T item) tipoDe,
) {
  final ordem = <String>[];
  final porChave = <String, List<T>>{};
  final rotulo = <String, String>{};
  for (final item in itens) {
    final limpo = tipoDe(item).trim();
    if (limpo.isEmpty) continue;
    final chave = limpo.toLowerCase();
    rotulo.putIfAbsent(chave, () => limpo);
    porChave.putIfAbsent(chave, () {
      ordem.add(chave);
      return <T>[];
    });
    porChave[chave]!.add(item);
  }
  return [
    for (final chave in ordem)
      EstoqueGrupo(tipo: rotulo[chave]!, itens: porChave[chave]!),
  ];
}
