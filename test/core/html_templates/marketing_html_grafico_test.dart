import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/html_templates/marketing_html_grafico.dart';

const _pontos = <MarketingGraficoPonto>[
  (titulo: 'Vagem de 1 grão', testemunha: 6, teste: 10),
  (titulo: 'Grãos <totais>', testemunha: 533, teste: 643),
];

void main() {
  test('completo: um gráfico, mesma escala, título escapado', () {
    final html = MarketingHtmlGrafico.render(
      _pontos,
      individual: false,
      nomeTestemunha: 'Testemunha',
      nomeProduto: 'Produto',
    );
    expect(html, contains('mk-chart-completo'));
    expect('mk-chart-grupo'.allMatches(html), hasLength(2));
    expect(html, contains('height:100.0%'));
    expect(html, contains('height:3.0%'));
    expect(html, contains('Grãos &lt;totais&gt;'));
    expect(html, isNot(contains('<totais>')));
  });

  test('individual: escala própria por parâmetro', () {
    final html = MarketingHtmlGrafico.render(
      _pontos,
      individual: true,
      nomeTestemunha: 'Testemunha',
      nomeProduto: 'Produto',
    );
    expect(html, contains('mk-chart-individual'));
    expect('mk-chart-linha'.allMatches(html), hasLength(2));
    // O maior de cada parâmetro enche a faixa (78%), mesmo sendo 10 vs 643.
    expect('width:78.0%'.allMatches(html), hasLength(2));
  });

  test('sem parâmetros não gera nada', () {
    expect(
      MarketingHtmlGrafico.render(
        const [],
        individual: false,
        nomeTestemunha: 'a',
        nomeProduto: 'b',
      ),
      isEmpty,
    );
  });
}
