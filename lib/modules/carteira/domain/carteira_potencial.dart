/// Regra oficial: o percentual de um lançamento vale sobre o **potencial do
/// produtor** (área × quantidade por hectare da categoria), nunca sobre a meta.
///
/// Potencial: quanto o produtor pode comprar · Meta: quanto se quer vender na
/// safra · Vendido: soma do que foi fechado em cada produtor.
/// Ver `docs/CARTEIRA_CALCULOS.md`.
class CarteiraPotencial {
  CarteiraPotencial._();

  /// Unidade sem valor por hectare: o vendido é digitado no lançamento.
  static bool exigeValorDigitado(String unidadeCodigo) =>
      unidadeCodigo == 'reaisTotal';

  /// `null` quando falta área ou valor por hectare (ou a unidade não usa).
  static double? doProdutor({
    required double areaHa,
    required double? valorPorHa,
    required String unidadeCodigo,
  }) {
    if (exigeValorDigitado(unidadeCodigo)) return null;
    if (areaHa <= 0 || valorPorHa == null || valorPorHa <= 0) return null;
    return areaHa * valorPorHa;
  }
}

/// Dados de um lançamento necessários para somar vendido e perdido.
typedef ItemRealizado = ({
  String clienteId,
  double areaHa,
  double closedPercent,
  double valorDigitado,
  bool perdido,
});

/// Vendido e perdido na unidade da categoria.
class ResumoRealizado {
  const ResumoRealizado({
    this.vendido = 0,
    this.perdido = 0,
    this.produtoresSemBase = 0,
  });

  final double vendido;
  final double perdido;

  /// Produtores com lançamento que não dá para converter em valor.
  final int produtoresSemBase;

  /// Percentual da meta já vendido. Pode passar de 100.
  double percentualDaMeta(double? meta) =>
      meta == null || meta <= 0 ? 0 : vendido / meta * 100;

  static ResumoRealizado calcular(
    Iterable<ItemRealizado> itens, {
    required double? valorPorHa,
    required String unidadeCodigo,
  }) {
    var vendido = 0.0;
    var perdido = 0.0;
    final semBase = <String>{};
    final porProdutor = <String, List<ItemRealizado>>{};
    for (final item in itens) {
      porProdutor.putIfAbsent(item.clienteId, () => []).add(item);
    }

    for (final entry in porProdutor.entries) {
      final lancamentos = entry.value;
      if (CarteiraPotencial.exigeValorDigitado(unidadeCodigo)) {
        for (final l in lancamentos.where((l) => !l.perdido)) {
          vendido += l.valorDigitado;
          if (l.valorDigitado <= 0 && l.closedPercent > 0) {
            semBase.add(entry.key);
          }
        }
        continue;
      }

      final potencial = CarteiraPotencial.doProdutor(
        areaHa: lancamentos.first.areaHa,
        valorPorHa: valorPorHa,
        unidadeCodigo: unidadeCodigo,
      );
      if (potencial == null) {
        if (lancamentos.any((l) => l.closedPercent > 0)) semBase.add(entry.key);
        continue;
      }
      double soma(bool perdidos) => lancamentos
          .where((l) => l.perdido == perdidos)
          .fold(0.0, (s, l) => s + l.closedPercent)
          .clamp(0.0, 100.0);
      vendido += potencial * soma(false) / 100;
      perdido += potencial * soma(true) / 100;
    }

    return ResumoRealizado(
      vendido: vendido,
      perdido: perdido,
      produtoresSemBase: semBase.length,
    );
  }
}
