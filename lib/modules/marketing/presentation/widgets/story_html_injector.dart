import '../../../../core/html_templates/relatorio_html_renderer.dart';
import '../../domain/entities/avaliacao_item.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/entities/marketing_roi_calculation.dart';
import '../../domain/enums/case_tipo.dart';
import '../../domain/story_linhas_publicacao.dart';

/// Par de fotos do slide Antes/Depois da story.
typedef StoryFotosAntesDepois = ({String? antes, String? depois});

/// Escolhe as fotos do slide Antes/Depois.
///
/// Usa as fotos preenchidas do primeiro bloco com foto (`avaliacoes_json`,
/// normalmente a Comparação 1) na ordem dos lados: a primeira é o antes, a
/// segunda o depois. Se nenhum bloco tem foto (inclusive blocos só com
/// id/título), usa o par legado (`foto_antes_url`/`foto_depois_url`), também
/// só as preenchidas.
/// Com uma única foto, `depois` fica nulo — [injectStoryData] então mostra o
/// slide só com essa foto, sem o lado vazio.
StoryFotosAntesDepois storyFotosAntesDepois(MarketingCase marketingCase) {
  final bloco = marketingCase.avaliacoesLivres
      .where((b) => _urlsDoBloco(b).isNotEmpty)
      .firstOrNull;
  final candidatas = bloco != null
      ? _urlsDoBloco(bloco)
      : [marketingCase.fotoAntesUrl, marketingCase.fotoDepoisUrl];
  final preenchidas = [
    for (final url in candidatas)
      if (url != null && url.trim().isNotEmpty) url.trim(),
  ];
  return (
    antes: preenchidas.isNotEmpty ? preenchidas.first : null,
    depois: preenchidas.length > 1 ? preenchidas[1] : null,
  );
}

List<String?> _urlsDoBloco(AvaliacaoItem bloco) => [
  for (final url in [
    bloco.fotoLadoAPath,
    bloco.fotoLadoBPath,
    bloco.fotoLadoCPath,
  ])
    if (url != null && url.trim().isNotEmpty) url,
];

/// Injeta dados do [MarketingCase] nos marcadores do `assets/story.html`.
///
/// Ordem:
/// 1. Visibilidade a partir do case. No Resultado, faz E com as linhas da story.
/// 2. Remove `<!--IF:CHAVE-->...<!--/IF:CHAVE-->` quando a chave é falsa.
/// 3. Mantém só o `<!--STORY:tipo-->` do case. Sem sentinela, o HTML fica.
/// 4. Substitui `<!--MARCADOR-->`.
/// 5. Fotos e logo.
///
/// Texto livre passa por [RelatorioHtmlRenderer.escapeHtml].
/// Números, safra, ROI formatado e data URIs não são escapados.
/// Cultura vem das avaliações livres e nunca vira traço.
String injectStoryData(
  String html,
  MarketingCase marketingCase, {
  String? fotoSrc,
  String? fotoAntesSrc,
  String? fotoDepoisSrc,
  String? logoSrc,
}) {
  final roi = marketingCase.computeRoi();
  final ganho = _ganhoText(marketingCase, roi);
  final roiValor = _roiValorText(roi, marketingCase);
  final roiSacas = _roiSacasText(roi, marketingCase);
  final areaRaw = _areaText(marketingCase);
  final safra = _safraText(marketingCase);
  final produtorRaw = marketingCase.produtorFazenda.trim();
  final inicialRaw = produtorRaw.isEmpty ? '—' : produtorRaw[0].toUpperCase();
  final municipioRaw = marketingCase.localizacaoTexto.trim();
  final depoimentoRaw = _firstNonEmpty([
    marketingCase.conclusaoTecnica,
    marketingCase.conclusao,
    marketingCase.descricao,
  ]);
  final consultorRaw = marketingCase.nomeVendedor?.trim() ?? '';
  final produtoRaw = marketingCase.produtoUtilizado.trim();
  final categoriaRaw = _categoriaLabel(marketingCase.tipo);
  final testemunha = marketingCase.prodSemProduto != null
      ? _formatNumber(marketingCase.prodSemProduto!)
      : '—';
  final comProduto = marketingCase.prodComProduto != null
      ? _formatNumber(marketingCase.prodComProduto!)
      : '—';

  String? cultura;
  for (final item in marketingCase.avaliacoesLivres) {
    final t = item.cultura?.trim();
    if (t != null && t.isNotEmpty) {
      cultura = t;
      break;
    }
  }

  final showGanho = _present(ganho);
  final showRoiValor = _present(roiValor);
  final showRoiSacas = _present(roiSacas);
  final showArea = _present(areaRaw);

  // Unidade e frases só quando o ganho vem do cálculo em sc/ha; ganho digitado
  // à mão ou percentual aparece como está no cadastro.
  final ganhoCalculado =
      roi != null && (marketingCase.ganhoProdutividade?.trim().isEmpty ?? true);
  final ganhoNegativo = ganho.startsWith('-');
  final aMais = ganhoCalculado && roi.ganhoScHa > 0;

  // Antes/Depois e Avaliação ignoram a escolha: um JSON velho não esconde
  // o card deles. Só o Resultado cruza a flag com o interruptor.
  final linhas = marketingCase.tipo == CaseTipo.resultado
      ? marketingCase.storyLinhas
      : StoryLinhasPublicacao.todas;

  final flags = <String, bool>{
    'PRODUTO': produtoRaw.isNotEmpty && linhas.produto,
    'CULTURA': cultura != null,
    'DEPOIMENTO': depoimentoRaw != null,
    'MUNICIPIO': municipioRaw.isNotEmpty,
    'PRODUTOR': produtorRaw.isNotEmpty,
    'CONSULTOR': consultorRaw.isNotEmpty,
    'GANHO': showGanho && linhas.ganho,
    'ROI_VALOR': showRoiValor && linhas.retorno,
    'ROI_SACAS': showRoiSacas,
    'AREA': showArea,
    'TESTEMUNHA': marketingCase.prodSemProduto != null,
    'COM_PRODUTO': marketingCase.prodComProduto != null,
    'UNIDADE': ganhoCalculado,
    'A_MAIS': aMais,
    'SEM_A_MAIS': !aMais,
    'DE_PARA':
        ganhoCalculado &&
        marketingCase.prodSemProduto != null &&
        marketingCase.prodComProduto != null &&
        linhas.dePara,
    'MARCA': linhas.marca,
  };

  var out = _stripFalseIfs(html, flags);
  out = _keepStoryBlock(out, marketingCase.tipo);
  if (marketingCase.tipo == CaseTipo.resultado && linhas.todasDesligadas) {
    out = _marcarStorySoFoto(out);
  }

  final municipio = municipioRaw.isEmpty ? '—' : _escapeText(municipioRaw);
  final produtor = produtorRaw.isEmpty ? '—' : _escapeText(produtorRaw);
  final produto = produtoRaw.isEmpty ? '—' : _escapeText(produtoRaw);
  final depoimento = depoimentoRaw == null ? '—' : _escapeText(depoimentoRaw);
  final consultor = consultorRaw.isEmpty ? '—' : _escapeText(consultorRaw);
  final categoria = _escapeText(categoriaRaw);
  final area = showArea ? _escapeText(areaRaw) : '—';
  final inicial = _escapeText(inicialRaw);
  final ganhoEscaped = showGanho ? _escapeText(ganho) : '—';

  final markers = <String, String>{
    'LOCALIZAÇÃO': municipio,
    'MUNICIPIO': municipio,
    'PRODUTOR': produtor,
    'FAZENDA': produtor,
    'PRODUTO': produto,
    'GANHO': ganhoEscaped,
    'ROI_VALOR': showRoiValor ? roiValor : '—',
    'ROI_SACAS': showRoiSacas ? roiSacas : '—',
    'AREA': area,
    'SAFRA': safra,
    'DEPOIMENTO': depoimento,
    'INICIAL': inicial,
    'CONSULTOR': consultor,
    'CATEGORIA': categoria,
    'CULTURA': cultura == null ? '' : _escapeText(cultura),
    'TESTEMUNHA': testemunha,
    'COM_PRODUTO': comProduto,
    'UNIDADE': 'sc/ha',
    'SINAL': ganhoNegativo ? '' : '+',
  };

  // Um único passe — evita que um valor injetado seja engolido pelo próximo.
  out = out.replaceAllMapped(RegExp('<!--([A-ZÁÉÍÓÚÂÊÔÃÕÇ_]+)-->[^<]*'), (
    match,
  ) {
    final key = match.group(1)!;
    return markers[key] ?? match.group(0)!;
  });

  // Evita "R$ R$" quando o template já prefixa a moeda.
  out = out.replaceAll('R\$ R\$', 'R\$ ');

  out = out.replaceAll('{{PLANO}}', marketingCase.visibilidade.toValue());

  final logo = logoSrc?.trim() ?? '';
  out = out.replaceAll('{{LOGO_URL}}', logo);

  final principal = fotoSrc?.trim() ?? '';
  out = out.replaceAll('{{FOTO_BASE64}}', principal);
  out = out.replaceAll('{{FOTO_URL}}', principal);
  if (principal.isNotEmpty) {
    out = _replacePhotoPlaceholder(
      out,
      className: 'hero-photo-placeholder',
      src: principal,
      alt: 'Foto do Resultado',
    );
  }

  final antes = fotoAntesSrc?.trim() ?? '';
  out = out.replaceAll('{{FOTO_ANTES_BASE64}}', antes);
  if (antes.isNotEmpty) {
    out = _replacePhotoPlaceholder(
      out,
      className: 'compare-placeholder before',
      src: antes,
      alt: 'Foto Antes',
    );
  }

  final depois = fotoDepoisSrc?.trim() ?? '';
  out = out.replaceAll('{{FOTO_DEPOIS_BASE64}}', depois);
  if (depois.isNotEmpty) {
    out = _replacePhotoPlaceholder(
      out,
      className: 'compare-placeholder after',
      src: depois,
      alt: 'Foto Depois',
    );
  }

  if (marketingCase.tipo == CaseTipo.antesDepois) {
    out = _withNomesDasFotos(out, marketingCase);
  }

  if (marketingCase.tipo == CaseTipo.antesDepois &&
      antes.isNotEmpty &&
      depois.isEmpty) {
    out = _withSingleComparePhoto(out);
  }

  return out;
}

/// Troca "Antes"/"Depois" do modelo pelos nomes dados às duas fotos do story.
/// Case legado, sem blocos com foto, mantém o texto do modelo.
String _withNomesDasFotos(String html, MarketingCase c) {
  // Mesmo bloco de onde saem as fotos em [storyFotosAntesDepois].
  final item = c.avaliacoesLivres
      .where((b) => _urlsDoBloco(b).isNotEmpty)
      .firstOrNull;
  if (item == null) return html;
  final nomes = [
    for (final (foto, nome) in [
      (item.fotoLadoAPath, item.nomeLadoA),
      (item.fotoLadoBPath, item.nomeLadoB),
      (item.fotoLadoCPath, item.nomeLadoC ?? ''),
    ])
      if (foto?.trim().isNotEmpty ?? false) nome.trim(),
  ];
  final primeiro = nomes.first;
  final segundo = nomes.length > 1 ? nomes[1] : '';
  if (primeiro == 'Antes' && (segundo == 'Depois' || nomes.length == 1)) {
    return html;
  }
  String rotulo(String nome) => nome.isEmpty
      ? ''
      : '<div class="compare-side-label">${_escapeText(nome)}</div>';
  return html
      .replaceFirst(
        '<div class="compare-side-label">Antes</div>',
        rotulo(primeiro),
      )
      .replaceFirst(
        '<div class="compare-side-label">Depois</div>',
        rotulo(segundo),
      )
      .replaceFirst(
        '<div class="kicker">Antes e depois</div>',
        '<div class="kicker">Comparativo</div>',
      );
}

/// Uma só foto no slide: some o lado "Depois" vazio e o divisor, e também o
/// rótulo "Antes", o valor da testemunha e o gradiente do lado que sobrou —
/// eles só fazem sentido numa comparação entre duas fotos.
String _withSingleComparePhoto(String html) {
  const style = '''
<style id="sf-story-single-photo">
.compare-photos { grid-template-rows: 1fr; }
.compare-side.after, .compare-divider { display: none; }
.compare-side.before .compare-side-label,
.compare-side.before .compare-side-value,
.compare-side.before .compare-side-overlay { display: none; }
</style>
''';
  if (html.contains('id="sf-story-single-photo"')) return html;
  if (html.contains('</head>')) {
    return html.replaceFirst('</head>', '$style</head>');
  }
  return html;
}

/// As cinco linhas desligadas: a foto fica só, com a moldura do plano.
/// Não usar quando o texto sumiu só por falta de dado.
String _marcarStorySoFoto(String html) {
  const ja = '<main class="story split so-foto ';
  if (html.contains(ja)) return html;
  return html.replaceFirst('<main class="story split ', ja);
}

String _stripFalseIfs(String html, Map<String, bool> flags) {
  var out = html;
  for (final entry in flags.entries) {
    if (entry.value) continue;
    final key = RegExp.escape(entry.key);
    out = out.replaceAll(RegExp('<!--IF:$key-->[\\s\\S]*?<!--/IF:$key-->'), '');
  }
  return out;
}

String _keepStoryBlock(String html, CaseTipo tipo) {
  if (!html.contains('<!--STORY:')) return html;
  final keep = _storyKey(tipo);
  return html.replaceAllMapped(
    RegExp('<!--STORY:([a-z_]+)-->[\\s\\S]*?<!--/STORY:\\1-->'),
    (match) => match.group(1) == keep ? match.group(0)! : '',
  );
}

String _storyKey(CaseTipo tipo) {
  switch (tipo) {
    case CaseTipo.resultado:
      return 'resultado';
    case CaseTipo.antesDepois:
      return 'antes_depois';
    case CaseTipo.avaliacao:
      return 'avaliacao';
  }
}

bool _present(String value) {
  final t = value.trim();
  return t.isNotEmpty && t != '—' && t != '-' && t != '–';
}

String _replacePhotoPlaceholder(
  String html, {
  required String className,
  required String src,
  required String alt,
}) {
  final escapedClass = RegExp.escape(className);
  final pattern = RegExp(
    '<div class="$escapedClass"[\\s\\S]*?</div>',
    multiLine: true,
  );
  // Atrás, a foto desfocada preenche a tela; na frente, um <img> com a foto
  // inteira, cuja caixa acompanha a proporção dela para esfumar só as bordas.
  final cssSrc = src.replaceAll("'", '%27').replaceAll('"', '%22');
  final photo =
      '<div class="ph" role="img" aria-label="$alt" '
      'style="--foto:url(\'$cssSrc\')">'
      '<span class="ph-fill"></span>'
      '<img class="ph-full" src="$cssSrc" alt=""></div>';
  return html.replaceFirst(pattern, photo);
}

String _ganhoText(MarketingCase c, MarketingRoiCalculation? roi) {
  if (c.ganhoProdutividade != null && c.ganhoProdutividade!.trim().isNotEmpty) {
    return c.ganhoProdutividade!.trim().replaceFirst(RegExp(r'^\+'), '');
  }
  if (roi != null) {
    return _formatNumber(roi.ganhoScHa);
  }
  if (c.produtividadeValor != null) {
    return _formatNumber(c.produtividadeValor!);
  }
  if (c.mediaGanhoPercent != 0) {
    return _formatNumber(c.mediaGanhoPercent);
  }
  return '—';
}

String _roiValorText(MarketingRoiCalculation? roi, MarketingCase c) {
  if (roi != null) {
    return 'R\$ ${_formatMoney(roi.roiLiquidoRsHa)}/ha';
  }
  if (c.roi != null) {
    return 'R\$ ${_formatMoney(c.roi!.roiCalculado)}';
  }
  return '—';
}

String _roiSacasText(MarketingRoiCalculation? roi, MarketingCase c) {
  if (roi != null) return _formatNumber(roi.roiEmSacasHa);
  if (c.roi != null) return _formatNumber(c.roi!.roiCalculado);
  return '—';
}

String _areaText(MarketingCase c) {
  if (c.nomeTalhao != null && c.nomeTalhao!.trim().isNotEmpty) {
    if (c.tamanhoHa != null) {
      return '${c.nomeTalhao!.trim()} · ${_formatNumber(c.tamanhoHa!)} ha';
    }
    return c.nomeTalhao!.trim();
  }
  if (c.tamanhoHa != null) {
    return _formatNumber(c.tamanhoHa!);
  }
  return '—';
}

String _safraText(MarketingCase c) {
  final base = c.dataCase ?? c.criadoEm;
  final y = base.year;
  final next = (y + 1) % 100;
  return '$y/${next.toString().padLeft(2, '0')}';
}

String _categoriaLabel(CaseTipo tipo) {
  switch (tipo) {
    case CaseTipo.resultado:
      return 'Resultado';
    case CaseTipo.antesDepois:
      return 'Antes & Depois';
    case CaseTipo.avaliacao:
      return 'Avaliação';
  }
}

String _escapeText(String value) {
  return RelatorioHtmlRenderer.escapeHtml(value);
}

String? _firstNonEmpty(List<String?> values) {
  for (final v in values) {
    final t = v?.trim();
    if (t != null && t.isNotEmpty) return t;
  }
  return null;
}

String _formatNumber(double value) {
  return value.toStringAsFixed(1).replaceAll('.', ',');
}

String _formatMoney(double value) {
  return value.toStringAsFixed(2).replaceAll('.', ',');
}
