import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/carteira/domain/carteira_potencial.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/categoria_global.dart';

ItemRealizado item(
  String cliente,
  double area,
  double pct, {
  bool perdido = false,
  double valor = 0,
}) => (
  clienteId: cliente,
  areaHa: area,
  closedPercent: pct,
  valorDigitado: valor,
  perdido: perdido,
);

void main() {
  test('percentual vale sobre o potencial do produtor, não sobre a meta', () {
    final r = ResumoRealizado.calcular(
      [item('a', 749.29, 40), item('a', 749.29, 60, perdido: true)],
      valorPorHa: 18,
      unidadeCodigo: 'realPorHa',
    );
    expect(r.vendido, closeTo(5394.89, 0.01));
    expect(r.perdido, closeTo(8092.33, 0.01));
    expect(r.percentualDaMeta(200000), closeTo(2.7, 0.01));
  });

  test('produtores somam valores, não percentuais', () {
    final r = ResumoRealizado.calcular(
      [item('a', 100, 50), item('b', 300, 50)],
      valorPorHa: 2,
      unidadeCodigo: 'sacas60k',
    );
    expect(r.vendido, 400);
  });

  test('sem área ou sem valor por hectare fica fora e é contado', () {
    final semArea = ResumoRealizado.calcular(
      [item('a', 0, 1)],
      valorPorHa: 18,
      unidadeCodigo: 'realPorHa',
    );
    final semValor = ResumoRealizado.calcular(
      [item('a', 100, 1)],
      valorPorHa: null,
      unidadeCodigo: 'realPorHa',
    );
    expect([semArea.vendido, semValor.vendido], [0, 0]);
    expect([semArea.produtoresSemBase, semValor.produtoresSemBase], [1, 1]);
  });

  test('R\$ total usa o valor digitado; perdido não soma', () {
    final r = ResumoRealizado.calcular(
      [item('a', 0, 30, valor: 1500), item('a', 0, 20, perdido: true)],
      valorPorHa: null,
      unidadeCodigo: 'reaisTotal',
    );
    expect(r.vendido, 1500);
    expect(r.produtoresSemBase, 0);
  });

  test('número salvo volta igual depois de editar', () {
    for (final v in [200000.0, 1.125, 99.5, 110.0, 0.164]) {
      expect(
        CategoriaGlobal.parseValorBr(CategoriaGlobal.textoParaEdicao(v)),
        v,
      );
    }
    expect(CategoriaGlobal.parseValorBr('200.000'), 200000);
    expect(CategoriaGlobal.parseValorBr('1.100'), 1100);
    expect(CategoriaGlobal.parseValorBr('1.500.000'), 1500000);
  });
}
