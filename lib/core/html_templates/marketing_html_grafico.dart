import 'relatorio_html_renderer.dart';

/// Parâmetro já reduzido ao que o gráfico precisa.
typedef MarketingGraficoPonto = ({
  String titulo,
  double testemunha,
  double teste,
});

/// Gráfico de barras do comparativo, em HTML/CSS puro (sem SVG nem JS), para
/// sair igual no webview, no PDF e no PPTX.
///
/// - Completo: um gráfico com todos os parâmetros, na mesma escala.
/// - Individual: uma linha por parâmetro, cada uma com a escala dela.
abstract final class MarketingHtmlGrafico {
  static String render(
    List<MarketingGraficoPonto> pontos, {
    required bool individual,
    required String nomeTestemunha,
    required String nomeProduto,
  }) {
    if (pontos.isEmpty) return '';
    final corpo = individual ? _individual(pontos) : _completo(pontos);
    return '<div class="mk-chart ${individual ? 'mk-chart-individual' : 'mk-chart-completo'}">'
        '$corpo'
        '<div class="mk-chart-legenda">'
        '<span class="mk-chart-chave testemunha">${RelatorioHtmlRenderer.escapeHtml(nomeTestemunha)}</span>'
        '<span class="mk-chart-chave produto">${RelatorioHtmlRenderer.escapeHtml(nomeProduto)}</span>'
        '</div></div>';
  }

  static String _completo(List<MarketingGraficoPonto> pontos) {
    final maximo = _maximo(pontos);
    final grupos = pontos
        .map(
          (p) =>
              '<div class="mk-chart-grupo">'
              '<div class="mk-chart-barras">'
              '${_coluna(p.testemunha, maximo, 'testemunha')}'
              '${_coluna(p.teste, maximo, 'produto')}'
              '</div>'
              '<span class="mk-chart-titulo">${RelatorioHtmlRenderer.escapeHtml(p.titulo)}</span>'
              '</div>',
        )
        .join();
    return '<div class="mk-chart-area">$grupos</div>';
  }

  static String _individual(List<MarketingGraficoPonto> pontos) {
    return pontos.map((p) {
      final maximo = _maximo([p]);
      return '<div class="mk-chart-linha">'
          '<span class="mk-chart-titulo">${RelatorioHtmlRenderer.escapeHtml(p.titulo)}</span>'
          '${_faixa(p.testemunha, maximo, 'testemunha')}'
          '${_faixa(p.teste, maximo, 'produto')}'
          '</div>';
    }).join();
  }

  static String _coluna(double valor, double maximo, String classe) {
    return '<div class="mk-chart-coluna">'
        '<span class="mk-chart-valor">${_numero(valor)}</span>'
        '<span class="mk-chart-barra $classe" style="height:${_pct(valor, maximo)}%"></span>'
        '</div>';
  }

  static String _faixa(double valor, double maximo, String classe) {
    return '<div class="mk-chart-faixa">'
        '<span class="mk-chart-barra-h $classe" style="width:${_pctFaixa(valor, maximo)}%"></span>'
        '<span class="mk-chart-valor">${_numero(valor)}</span>'
        '</div>';
  }

  static double _maximo(List<MarketingGraficoPonto> pontos) {
    var maximo = 0.0;
    for (final p in pontos) {
      if (p.testemunha > maximo) maximo = p.testemunha;
      if (p.teste > maximo) maximo = p.teste;
    }
    return maximo <= 0 ? 1 : maximo;
  }

  /// Valor pequeno ainda aparece como barra (mínimo de 3%).
  static String _pct(double valor, double maximo) {
    if (valor <= 0) return '0';
    final pct = (valor / maximo * 100).clamp(3.0, 100.0);
    return pct.toStringAsFixed(1);
  }

  /// A faixa deixa 20% da linha para o número ao lado da barra.
  static String _pctFaixa(double valor, double maximo) {
    if (valor <= 0) return '0';
    final pct = (valor / maximo * 78).clamp(2.0, 78.0);
    return pct.toStringAsFixed(1);
  }

  static String _numero(double valor) {
    final texto = valor == valor.roundToDouble()
        ? valor.toStringAsFixed(0)
        : valor.toStringAsFixed(1).replaceAll('.', ',');
    return texto;
  }
}
