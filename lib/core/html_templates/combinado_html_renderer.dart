import 'relatorio_html_renderer.dart';

/// Capítulo de um relatório combinado: miolo de um tipo existente, sem envelope.
class CombinadoHtmlChapter {
  final String kind;
  final DateTime occurredAt;
  final String title;
  final String fragmentHtml;

  /// Talhão ou fazenda do capítulo. Distingue registros de mesma data e tipo.
  final String place;

  const CombinadoHtmlChapter({
    required this.kind,
    required this.occurredAt,
    required this.title,
    required this.fragmentHtml,
    this.place = '',
  });
}

/// R-COMBINADO-PRODUTOR — um letterhead, capítulos em ordem cronológica.
class CombinadoHtmlRenderer {
  static Future<String> render({
    required String clienteNome,
    required List<CombinadoHtmlChapter> chapters,
    String? reportBrandName,
    String? reportLogoPath,
    String? consultantName,
    String? consultantRole,
  }) async {
    var tpl = await RelatorioHtmlRenderer.loadTemplate(
      'relatorio_combinado.html',
    );
    final branding = await RelatorioHtmlRenderer.brandingPlaceholders(
      customBrandName: reportBrandName,
      customLogoPath: reportLogoPath,
      consultantName: consultantName,
      consultantRole: consultantRole,
    );

    final sorted = sortChronologically(chapters);
    final dates = sorted.map((c) => c.occurredAt).toList();
    final periodoInicio = dates.isNotEmpty
        ? RelatorioHtmlRenderer.formatDate(dates.first)
        : '';
    final periodoFim = dates.isNotEmpty
        ? RelatorioHtmlRenderer.formatDate(dates.last)
        : '';
    final periodo = periodoInicio.isEmpty
        ? ''
        : periodoInicio == periodoFim
        ? periodoInicio
        : '$periodoInicio – $periodoFim';
    final contextoLinha = [
      if (periodo.isNotEmpty) periodo,
      if (sorted.isNotEmpty)
        '${sorted.length} ${sorted.length == 1 ? 'relatório' : 'relatórios'}',
    ].join(' · ');
    final consultant = consultantName?.trim() ?? '';
    final role = consultantRole?.trim() ?? '';

    final tocHtml = _buildTocHtml(sorted);
    final capitulosHtml = sorted.isEmpty
        ? '<p class="sf-muted">Nenhum relatório selecionado para combinar.</p>'
        : sorted
              .asMap()
              .entries
              .map((entry) => _renderChapter(entry.value, entry.key + 1))
              .join('\n');

    tpl = RelatorioHtmlRenderer.replacePlaceholders(tpl, {
      ...branding,
      'cliente_nome': RelatorioHtmlRenderer.escapeHtml(clienteNome),
      'contexto_linha': contextoLinha,
      'toc_html': tocHtml,
      'capitulos_html': capitulosHtml,
      'consultant_nome': RelatorioHtmlRenderer.escapeHtml(consultant),
      'consultant_role': RelatorioHtmlRenderer.escapeHtml(role),
      'emitido_em': RelatorioHtmlRenderer.formatDate(DateTime.now()),
    });

    tpl = RelatorioHtmlRenderer.resolveIfBlock(
      tpl,
      'toc_html',
      include: tocHtml.isNotEmpty,
    );
    tpl = RelatorioHtmlRenderer.resolveIfBlock(
      tpl,
      'contexto_linha',
      include: contextoLinha.isNotEmpty,
    );
    tpl = RelatorioHtmlRenderer.resolveIfBlock(
      tpl,
      'consultant_nome',
      include: consultant.isNotEmpty,
    );
    tpl = RelatorioHtmlRenderer.resolveIfBlock(
      tpl,
      'consultant_role',
      include: role.isNotEmpty,
    );

    return RelatorioHtmlRenderer.finalizeDocument(tpl);
  }

  /// Ordem do papel: mais antigo → mais recente; empate visita → ocorrência → marketing.
  static List<CombinadoHtmlChapter> sortChronologically(
    List<CombinadoHtmlChapter> chapters,
  ) {
    final sorted = [...chapters];
    sorted.sort((a, b) {
      final byDate = a.occurredAt.compareTo(b.occurredAt);
      if (byDate != 0) return byDate;
      return kindRank(a.kind).compareTo(kindRank(b.kind));
    });
    return sorted;
  }

  static int kindRank(String kind) {
    switch (kind) {
      case 'visita':
        return 0;
      case 'ocorrencia':
        return 1;
      case 'resultado':
        return 2;
      case 'lado_a_lado':
        return 3;
      case 'avaliacao':
        return 4;
      case 'pressao':
        return 5;
      case 'evolucao':
        return 6;
      default:
        return 7;
    }
  }

  static String kindLabel(String kind) {
    switch (kind) {
      case 'visita':
        return 'Visita';
      case 'ocorrencia':
        return 'Ocorrência';
      case 'resultado':
        return 'Resultado';
      case 'lado_a_lado':
        return 'Lado a lado';
      case 'avaliacao':
        return 'Avaliação';
      case 'evolucao':
        return 'Evolução do talhão';
      case 'pressao':
        return 'Pressão de pragas';
      default:
        return kind;
    }
  }

  /// Âncora estável no HTML combinado (`#capitulo-N`).
  static String chapterAnchorId(int index) => 'capitulo-$index';

  /// " · lugar", ou vazio quando não há lugar ou ele repete o título (ex.:
  /// visita sem talhão numa fazenda sem nome, onde os dois viram o mesmo
  /// texto "Fazenda não identificada").
  static String _placeSuffix(CombinadoHtmlChapter chapter) {
    final place = chapter.place.trim();
    if (place.isEmpty) return '';
    if (place.toLowerCase() == chapter.title.trim().toLowerCase()) return '';
    return ' · ${RelatorioHtmlRenderer.escapeHtml(place)}';
  }

  static String _buildTocHtml(List<CombinadoHtmlChapter> sorted) {
    if (sorted.length < 2) return '';
    final items = <String>[];
    for (var i = 0; i < sorted.length; i++) {
      final chapter = sorted[i];
      final anchor = chapterAnchorId(i + 1);
      final kind = RelatorioHtmlRenderer.escapeHtml(kindLabel(chapter.kind));
      final date = RelatorioHtmlRenderer.formatDate(chapter.occurredAt);
      final title = RelatorioHtmlRenderer.escapeHtml(chapter.title);
      final place = _placeSuffix(chapter);
      items.add(
        '<li class="sf-toc-item"><a class="sf-toc-link" href="#$anchor">'
        '<span class="sf-toc-kind">$kind</span> '
        '<span class="sf-toc-date">$date</span> — '
        '<span class="sf-toc-title">$title</span>$place</a></li>',
      );
    }
    return '''
<nav class="sf-toc" aria-label="Sumário">
  <h2 class="sf-toc-heading">Sumário</h2>
  <ol class="sf-toc-list">
    ${items.join('\n    ')}
  </ol>
</nav>''';
  }

  static String marketingKindFromTipo(String tipo) {
    switch (tipo) {
      case 'antes_depois':
        return 'lado_a_lado';
      case 'avaliacao':
        return 'avaliacao';
      case 'resultado':
      default:
        return 'resultado';
    }
  }

  static String _renderChapter(CombinadoHtmlChapter chapter, int index) {
    final anchor = chapterAnchorId(index);
    final kind = RelatorioHtmlRenderer.escapeHtml(kindLabel(chapter.kind));
    final date = RelatorioHtmlRenderer.formatDate(chapter.occurredAt);
    final title = RelatorioHtmlRenderer.escapeHtml(chapter.title);
    final iso = RelatorioHtmlRenderer.escapeHtml(
      chapter.occurredAt.toUtc().toIso8601String(),
    );
    final placeKicker = _placeSuffix(chapter);
    final kindAttr = RelatorioHtmlRenderer.escapeHtml(chapter.kind);
    return '''
<article id="$anchor" class="sf-chapter" data-kind="$kindAttr" data-occurred-at="$iso">
  <header class="sf-chapter-head">
    <p class="sf-chapter-kicker">$kind · $date$placeKicker</p>
    <h2 class="sf-chapter-title">$title</h2>
  </header>
  <div class="sf-chapter-body">
    ${chapter.fragmentHtml}
  </div>
</article>''';
  }
}
