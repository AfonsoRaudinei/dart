import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../utils/app_logger.dart';
import 'report_photo_links.dart';
import 'report_pptx_cover_band.dart';
import 'report_pptx_pack_types.dart';
import 'report_pptx_programmatic_packer.dart';
import 'report_pptx_shell_packer.dart';
import 'relatorio_html_renderer.dart';

/// Asset OOXML (tema Humanizado, ~40 KiB) — ver `tool/build_soloforte_report_shell.py`.
@visibleForTesting
const kReportPptxShellAsset =
    'assets/html_templates/soloforte_report_shell.pptx';

const _slidePhotoMaxDimension = 1440;

/// Máximo de fotos incluídas no `.pptx`; as demais são descartadas.
@visibleForTesting
const int kPptxMaxPhotos = 40;

/// Teto da soma dos JPEGs (bytes) incluídos no `.pptx`.
@visibleForTesting
const int kPptxMaxMediaBytes = 25 * 1024 * 1024;

/// Estimativa conservadora de caracteres por linha (corpo a 18 pt).
@visibleForTesting
const int kPptxCharsPerLine = 60;

/// Linhas de corpo por slide.
@visibleForTesting
const int kPptxSlideBodyMaxLines = 12;

/// Teto de caracteres de corpo por slide de texto.
@visibleForTesting
const int kPptxSlideBodyMaxChars = kPptxCharsPerLine * kPptxSlideBodyMaxLines;

/// JPEG já reduzido (nunca ampliado) com suas dimensões reais em pixels.
class _SlideImage {
  const _SlideImage({
    required this.bytes,
    required this.width,
    required this.height,
  });
  final Uint8List bytes;
  final int width;
  final int height;
}

/// Top-level para rodar em isolate via `compute`.
///
/// Devolve `null` se os bytes não são uma imagem decodificável — nunca bytes
/// crus rotulados como JPEG. Só reduz quando `max(w, h) > _slidePhotoMaxDimension`.
_SlideImage? _compressForSlide(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final oriented = img.bakeOrientation(decoded);
  final longest = oriented.width >= oriented.height
      ? oriented.width
      : oriented.height;
  final output = longest > _slidePhotoMaxDimension
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height
              ? _slidePhotoMaxDimension
              : null,
          height: oriented.height > oriented.width
              ? _slidePhotoMaxDimension
              : null,
          interpolation: img.Interpolation.average,
        )
      : oriented;
  final jpg = Uint8List.fromList(img.encodeJpg(output, quality: 82));
  return _SlideImage(bytes: jpg, width: output.width, height: output.height);
}

/// Gera `.pptx` (OOXML) a partir do HTML editorial de relatório.
class ReportPptxBuilder {
  const ReportPptxBuilder();
  Future<Uint8List> build({
    required String reportTitle,
    required String html,
  }) async {
    final coverTitle = _stripTags(
      _extractFirstGroup(
            html,
            RegExp(
              r'<h1[^>]*class="sf-title"[^>]*>([\s\S]*?)</h1>',
              caseSensitive: false,
            ),
          ) ??
          reportTitle,
    );
    final coverContext = _stripTags(
      _extractFirstGroup(
            html,
            RegExp(
              r'<p[^>]*class="sf-subtitle"[^>]*>([\s\S]*?)</p>',
              caseSensitive: false,
            ),
          ) ??
          '',
    );
    // Produto e assinatura ficam fora das seções; entram na capa.
    final coverProduct = _stripTags(
      _extractFirstGroup(
            html,
            RegExp(
              r'<p[^>]*class="sf-product"[^>]*>([\s\S]*?)</p>',
              caseSensitive: false,
            ),
          ) ??
          '',
    );
    final coverLines = [
      coverProduct,
      coverContext,
      ..._signatures(html),
    ].where((line) => line.isNotEmpty).toList();
    final coverDocType = _stripTags(
      _extractFirstGroup(
            html,
            RegExp(
              r'<span[^>]*class="(?:[^"]*\s)?sf-doc-type(?:\s[^"]*)?"[^>]*>([\s\S]*?)</span>',
              caseSensitive: false,
            ),
          ) ??
          '',
    );
    final sections = _parseSections(html);
    final photos = ReportPhotoLinks.extractPhotos(html);
    final logo = await _loadLogo();
    // Faixa do topo e selo do logo saem do HTML: a capa fica igual ao PDF.
    final band = ReportPptxCoverBand.fromHtml(html);
    final textSlides = <_SlideBody>[];
    if (coverLines.isEmpty) {
      textSlides.add(
        _SlideBody(
          title: coverTitle,
          kicker: coverDocType,
          kind: ReportPptxSlideKind.cover,
          band: band,
        ),
      );
    } else {
      final coverPages = _paginate([
        for (final line in coverLines) _Paragraph.plain(line),
      ]);
      for (var i = 0; i < coverPages.length; i++) {
        textSlides.add(
          _SlideBody(
            title: i == 0
                ? coverTitle
                : '$coverTitle (${i + 1}/${coverPages.length})',
            kicker: i == 0 ? coverDocType : '',
            paragraphs: coverPages[i],
            kind: i == 0
                ? ReportPptxSlideKind.cover
                : ReportPptxSlideKind.content,
            band: i == 0 ? band : null,
          ),
        );
      }
    }
    for (final section in sections) {
      if (section.paragraphs.isEmpty) continue;
      final pages = _paginate(section.paragraphs);
      for (var i = 0; i < pages.length; i++) {
        textSlides.add(
          _SlideBody(
            title: i == 0
                ? section.title
                : '${section.title} (${i + 1}/${pages.length})',
            paragraphs: pages[i],
            kind: i == 0 && pages[i].isEmpty
                ? ReportPptxSlideKind.section
                : ReportPptxSlideKind.content,
          ),
        );
      }
    }
    final photoSlides = <_SlideBody>[];
    var mediaBytes = 0;
    var includedPhotos = 0;
    var limitReached = false;
    var droppedByLimit = 0;
    for (final row in _photoRows(html, photos)) {
      final ready = <({_SlideImage image, String label})>[];
      for (final placed in row) {
        if (limitReached || includedPhotos >= kPptxMaxPhotos) {
          droppedByLimit++;
          continue;
        }
        final image = await _photoBytes(placed.photo);
        if (image == null || image.bytes.isEmpty) continue;
        if (mediaBytes + image.bytes.length > kPptxMaxMediaBytes) {
          limitReached = true;
          droppedByLimit++;
          continue;
        }
        mediaBytes += image.bytes.length;
        includedPhotos++;
        ready.add((image: image, label: placed.label));
      }
      if (ready.isEmpty) continue;
      if (ready.length == 1) {
        photoSlides.add(
          _SlideBody(
            title: ready.first.label,
            image: ready.first.image,
            imageExt: 'jpeg',
            kind: ReportPptxSlideKind.photo,
          ),
        );
        continue;
      }
      final left = ready[0].label;
      final right = ready[1].label;
      final title = [left, right].where((s) => s.isNotEmpty).join(' · ');
      photoSlides.add(
        _SlideBody(
          title: title.isEmpty ? 'Fotos' : title,
          image: ready[0].image,
          imageCaption: left,
          image2: ready[1].image,
          imageCaption2: right,
          imageExt: 'jpeg',
          kind: ReportPptxSlideKind.photo,
        ),
      );
    }
    if (droppedByLimit > 0) {
      AppLogger.warning(
        'PPTX: $droppedByLimit foto(s) fora do arquivo '
        '(limite: $kPptxMaxPhotos fotos / $kPptxMaxMediaBytes bytes)',
        tag: 'ReportPptxBuilder',
      );
      final notice = droppedByLimit == 1
          ? '+1 foto não incluída (limite do arquivo)'
          : '+$droppedByLimit fotos não incluídas (limite do arquivo)';
      final last = textSlides.last;
      if (_linesOf(last.paragraphs) + 1 <= kPptxSlideBodyMaxLines) {
        textSlides[textSlides.length - 1] = _SlideBody(
          title: last.title,
          kicker: last.kicker,
          paragraphs: [...last.paragraphs, _Paragraph.plain(notice)],
          kind: last.kind,
        );
      } else {
        textSlides.add(
          _SlideBody(
            title: 'Fotos',
            paragraphs: [_Paragraph.plain(notice)],
            kind: ReportPptxSlideKind.content,
          ),
        );
      }
    }

    return await _packArchive([
      ...textSlides,
      ...photoSlides,
      _SlideBody(
        title: 'SoloForte',
        image: logo,
        imageExt: 'png',
        kind: ReportPptxSlideKind.closing,
      ),
    ]);
  }

  int _linesOf(List<_Paragraph> paragraphs) {
    var lines = 0;
    for (final paragraph in paragraphs) {
      lines += _paragraphLines(paragraph);
    }
    return lines;
  }

  /// Uma ficha conta como 1 linha (ou mais se o valor for longo) e não se
  /// parte entre slides. Prosa quebra por palavra no teto de caracteres.
  List<List<_Paragraph>> _paginate(List<_Paragraph> paragraphs) {
    final pages = <List<_Paragraph>>[];
    var current = <_Paragraph>[];
    var currentLines = 0;
    void flush() {
      if (current.isEmpty) return;
      pages.add(current);
      current = <_Paragraph>[];
      currentLines = 0;
    }

    void addPiece(_Paragraph piece) {
      final lines = _paragraphLines(piece);
      if (current.isNotEmpty && currentLines + lines > kPptxSlideBodyMaxLines) {
        flush();
      }
      current.add(piece);
      currentLines += lines;
    }

    for (final paragraph in paragraphs) {
      if (paragraph.isRow) {
        addPiece(paragraph);
        continue;
      }
      for (final piece in _splitParagraph(paragraph.text)) {
        addPiece(_Paragraph.plain(piece));
      }
    }
    flush();
    return pages;
  }

  int _paragraphLines(_Paragraph paragraph) {
    final length = paragraph.isRow
        ? paragraph.value.length
        : paragraph.text.length;
    if (length <= kPptxCharsPerLine) return 1;
    return (length + kPptxCharsPerLine - 1) ~/ kPptxCharsPerLine;
  }

  List<String> _splitParagraph(String paragraph) {
    if (paragraph.length <= kPptxSlideBodyMaxChars) return [paragraph];
    final pieces = <String>[];
    var buffer = StringBuffer();
    var length = 0;
    void flush() {
      if (length > 0) pieces.add(buffer.toString());
      buffer = StringBuffer();
      length = 0;
    }

    for (var word in paragraph.split(' ')) {
      if (word.isEmpty) continue;
      // Palavra sozinha maior que o teto (ex.: URL): quebra por caractere.
      while (word.length > kPptxSlideBodyMaxChars) {
        flush();
        pieces.add(word.substring(0, kPptxSlideBodyMaxChars));
        word = word.substring(kPptxSlideBodyMaxChars);
      }
      final extra = length == 0 ? word.length : word.length + 1;
      if (length + extra > kPptxSlideBodyMaxChars) flush();
      if (length > 0) buffer.write(' ');
      buffer.write(word);
      length += length == 0 ? word.length : word.length + 1;
    }
    flush();
    return pieces;
  }

  /// Fotos da mesma `.sf-figure-grid` (duas colunas) saem juntas.
  /// Fora da grade, ou com `uma-foto` / largura total, cada foto fica só.
  List<List<_PlacedPhoto>> _photoRows(String html, List<ReportPhoto> photos) {
    final byIndex = {for (final photo in photos) photo.index: photo};
    final source = html.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    final rows = <List<_PlacedPhoto>>[];
    final tag = RegExp(
      r'<(/?)(div|figure|img)\b([^>]*)>',
      caseSensitive: false,
    );
    final grids = <int, _OpenGrid>{};
    var depth = 0;
    var figureStart = -1;

    _OpenGrid? openGrid() {
      for (var level = depth; level > 0; level--) {
        final grid = grids[level];
        if (grid != null) return grid;
      }
      return null;
    }

    void flush(_OpenGrid grid) {
      final pending = grid.pending;
      if (pending == null) return;
      rows.add([pending]);
      grid.pending = null;
    }

    void place(_PlacedPhoto item, {required bool pair}) {
      final grid = openGrid();
      if (!pair || grid == null || !grid.pair) {
        if (grid != null) flush(grid);
        rows.add([item]);
        return;
      }
      final pending = grid.pending;
      if (pending == null) {
        grid.pending = item;
        return;
      }
      rows.add([pending, item]);
      grid.pending = null;
    }

    for (final match in tag.allMatches(source)) {
      final closing = match.group(1) == '/';
      final name = match.group(2)!.toLowerCase();
      final attrs = match.group(3) ?? '';
      if (name == 'img') {
        if (closing || figureStart >= 0) continue;
        final index = int.tryParse(
          RegExp(r'data-sf-photo="(\d+)"').firstMatch(attrs)?.group(1) ?? '',
        );
        final photo = index == null ? null : byIndex[index];
        if (photo == null) continue;
        place(
          _PlacedPhoto(
            photo: photo,
            label: photo.caption ?? 'Foto ${photo.index + 1}',
          ),
          pair: false,
        );
        continue;
      }
      if (name == 'figure') {
        if (!closing) {
          if (figureStart < 0) figureStart = match.start;
          continue;
        }
        if (figureStart < 0) continue;
        final block = source.substring(figureStart, match.end);
        figureStart = -1;
        final placed = _photoInFigure(block, byIndex);
        if (placed == null) continue;
        final full =
            block.contains('grid-column: 1 / -1') ||
            block.contains('grid-column:1 / -1');
        final grid = openGrid();
        place(placed, pair: grid != null && grid.pair && !full);
        continue;
      }
      if (!closing) {
        depth++;
        final classes = RegExp(
          r'class="([^"]*)"',
          caseSensitive: false,
        ).firstMatch(attrs)?.group(1);
        if (classes != null && classes.contains('sf-figure-grid')) {
          grids[depth] = _OpenGrid(pair: !classes.contains('uma-foto'));
        }
        continue;
      }
      final grid = grids.remove(depth);
      if (grid != null) flush(grid);
      if (depth > 0) depth--;
    }
    for (final grid in grids.values) {
      flush(grid);
    }
    return rows;
  }

  _PlacedPhoto? _photoInFigure(String block, Map<int, ReportPhoto> byIndex) {
    final img = RegExp(r'<img\b[^>]*>', caseSensitive: false).firstMatch(block);
    if (img == null) return null;
    final index = int.tryParse(
      RegExp(r'data-sf-photo="(\d+)"').firstMatch(img.group(0)!)?.group(1) ??
          '',
    );
    final photo = index == null ? null : byIndex[index];
    if (photo == null) return null;
    final caption = RegExp(
      r'<figcaption\b[^>]*>([\s\S]*?)</figcaption>',
      caseSensitive: false,
    ).firstMatch(block);
    final fromCaption = caption == null
        ? ''
        : _stripTags(caption.group(1) ?? '');
    final label = fromCaption.isNotEmpty
        ? fromCaption
        : (photo.caption ?? 'Foto ${photo.index + 1}');
    return _PlacedPhoto(photo: photo, label: label);
  }

  Future<_SlideImage?> _photoBytes(ReportPhoto photo) async {
    try {
      Uint8List? raw;
      if (photo.isDataUri) {
        raw = photo.decodeBytes();
      } else if (photo.isNetwork) {
        final inlined = await RelatorioHtmlRenderer.resolvePhotoSrcForExport(
          photo.src,
        );
        if (!inlined.startsWith('data:image/')) return null;
        raw = UriData.parse(inlined).contentAsBytes();
      }
      if (raw == null || raw.isEmpty) return null;
      final image = await compute(_compressForSlide, raw);
      if (image == null) {
        AppLogger.warning(
          'PPTX: foto ${photo.index + 1} ignorada (formato não decodificável)',
          tag: 'ReportPptxBuilder',
        );
      }
      return image;
    } catch (e, st) {
      AppLogger.warning(
        'PPTX: foto ${photo.index + 1} ignorada (dados inválidos)\n$st',
        tag: 'ReportPptxBuilder',
        error: e,
      );
    }
    return null;
  }

  Future<_SlideImage> _loadLogo() async {
    final data = await rootBundle.load(
      RelatorioHtmlRenderer.soloForteLogoAsset,
    );
    final bytes = data.buffer.asUint8List();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return _SlideImage(bytes: bytes, width: 0, height: 0);
    }
    return _SlideImage(
      bytes: bytes,
      width: decoded.width,
      height: decoded.height,
    );
  }

  List<String> _shellParagraphStrings(_SlideBody slide) {
    final out = <String>[];
    if (slide.kind == ReportPptxSlideKind.cover && slide.kicker.isNotEmpty) {
      out.add(slide.kicker);
    }
    for (final paragraph in slide.paragraphs) {
      if (paragraph.isRow) {
        final parts = [
          paragraph.label,
          paragraph.value,
        ].where((s) => s.isNotEmpty);
        out.add(parts.join(': '));
      } else {
        out.add(paragraph.text);
      }
    }
    return out;
  }

  ReportPptxPackSlide _toPackSlide(_SlideBody slide) {
    return ReportPptxPackSlide(
      title: slide.title,
      kicker: slide.kicker,
      paragraphs: [
        for (final p in slide.paragraphs)
          p.isRow
              ? ReportPptxPackParagraph.row(label: p.label, value: p.value)
              : ReportPptxPackParagraph.plain(p.text),
      ],
      image: slide.image == null
          ? null
          : ReportPptxPackImage(
              bytes: slide.image!.bytes,
              width: slide.image!.width,
              height: slide.image!.height,
            ),
      image2: slide.image2 == null
          ? null
          : ReportPptxPackImage(
              bytes: slide.image2!.bytes,
              width: slide.image2!.width,
              height: slide.image2!.height,
            ),
      imageExt: slide.imageExt,
    );
  }

  Future<Uint8List> _packArchive(List<_SlideBody> slides) async {
    final closing = slides.where((s) => s.kind == ReportPptxSlideKind.closing);
    final fallbackLogo = closing.isNotEmpty && closing.last.image != null
        ? closing.last.image!
        : await _loadLogo();
    final programmaticSlides = [
      for (final slide in slides)
        if (slide.kind != ReportPptxSlideKind.closing) slide,
    ];

    try {
      final shellBytes = await rootBundle.load(kReportPptxShellAsset);
      final shellSlides = [
        for (final slide in slides)
          ReportPptxShellSlide(
            kind: slide.kind,
            title: slide.title,
            paragraphs: _shellParagraphStrings(slide),
            images: [
              if (slide.image != null)
                ReportPptxShellImage(
                  bytes: slide.image!.bytes,
                  ext: slide.imageExt ?? 'jpeg',
                  width: slide.image!.width,
                  height: slide.image!.height,
                  caption: slide.imageCaption,
                ),
              if (slide.image2 != null)
                ReportPptxShellImage(
                  bytes: slide.image2!.bytes,
                  ext: slide.imageExt ?? 'jpeg',
                  width: slide.image2!.width,
                  height: slide.image2!.height,
                  caption: slide.imageCaption2,
                ),
            ],
            band: slide.band?.band,
            bandLogo: slide.band?.logo,
          ),
      ];
      return ReportPptxShellPacker(xmlEscape: _xmlEscape).packShell(
        shellZip: shellBytes.buffer.asUint8List(
          shellBytes.offsetInBytes,
          shellBytes.lengthInBytes,
        ),
        slides: shellSlides,
      );
    } on FlutterError catch (e, st) {
      AppLogger.warning(
        'PPTX: shell Humanizado indisponível, uso fallback programático\n$st',
        tag: 'ReportPptxBuilder',
        error: e,
      );
      return ReportPptxProgrammaticPacker(xmlEscape: _xmlEscape).pack(
        [for (final s in programmaticSlides) _toPackSlide(s)],
        ReportPptxPackImage(
          bytes: fallbackLogo.bytes,
          width: fallbackLogo.width,
          height: fallbackLogo.height,
        ),
      );
    }
  }

  List<_HtmlSection> _parseSections(String html) {
    final pattern = RegExp(
      r'<h2[^>]*class="sf-section-title"[^>]*>(?:<span[^>]*>[\s\S]*?</span>)?([^<]*)</h2>([\s\S]*?)(?=<h2[^>]*class="sf-section-title"|</main>|$)',
      caseSensitive: false,
    );
    final list = <_HtmlSection>[];
    for (final match in pattern.allMatches(html)) {
      final title = _stripTags(match.group(1) ?? 'Seção');
      final raw = match.group(2) ?? '';
      final withoutFigures = raw.replaceAll(
        RegExp(r'<figure[\s\S]*?</figure>', caseSensitive: false),
        '',
      );
      final withoutImg = withoutFigures.replaceAll(
        RegExp(r'<img\b[^>]*>', caseSensitive: false),
        '',
      );
      list.add(
        _HtmlSection(title: title, paragraphs: _toParagraphs(withoutImg)),
      );
    }
    return list;
  }

  static final _blockBoundary = RegExp(
    r'</(?:p|div|li|tr|h[1-6]|ul|ol|table|section|blockquote)\s*>|<br\s*/?>',
    caseSensitive: false,
  );

  /// Ficha (`.sf-row`) vira um parágrafo com rótulo e valor; o resto quebra
  /// nas fronteiras de bloco (`</p>`, `<br>`…).
  List<_Paragraph> _toParagraphs(String html) {
    final result = <_Paragraph>[];
    final rowOpen = RegExp(
      r'<div\b[^>]*class="(?:[^"]*\s)?sf-row(?:\s[^"]*)?"[^>]*>',
      caseSensitive: false,
    );
    var cursor = 0;
    for (final match in rowOpen.allMatches(html)) {
      if (match.start < cursor) continue;
      result.addAll(_plainParagraphs(html.substring(cursor, match.start)));
      final close = _balancedClose(html, match.end, 'div');
      if (close == null) break;
      final inner = html.substring(match.end, close.$1);
      final label = _stripTags(_spanByClass(inner, 'sf-row-label') ?? '');
      final value = _stripTags(_spanByClass(inner, 'sf-row-value') ?? '');
      if (label.isNotEmpty || value.isNotEmpty) {
        result.add(_Paragraph.row(label: label, value: value));
      }
      cursor = close.$2;
    }
    if (cursor < html.length) {
      result.addAll(_plainParagraphs(html.substring(cursor)));
    }
    return result;
  }

  List<_Paragraph> _plainParagraphs(String html) {
    final marked = html.replaceAll(_blockBoundary, '\n');
    final noTags = marked.replaceAll(RegExp(r'<[^>]+>'), ' ');
    return [
      for (final paragraph in _decodeHtmlEntities(noTags).split('\n'))
        if (paragraph.replaceAll(RegExp(r'\s+'), ' ').trim().isNotEmpty)
          _Paragraph.plain(paragraph.replaceAll(RegExp(r'\s+'), ' ').trim()),
    ];
  }

  (int, int)? _balancedClose(String html, int from, String tag) {
    final openTag = RegExp('<$tag\\b[^>]*>', caseSensitive: false);
    final closeTag = RegExp('</$tag\\s*>', caseSensitive: false);
    var depth = 1;
    var i = from;
    while (i < html.length && depth > 0) {
      final rest = html.substring(i);
      final open = openTag.firstMatch(rest);
      final close = closeTag.firstMatch(rest);
      if (close == null) return null;
      if (open != null && open.start < close.start) {
        depth++;
        i += open.end;
      } else {
        depth--;
        final end = i + close.end;
        if (depth == 0) return (i + close.start, end);
        i = end;
      }
    }
    return null;
  }

  String? _spanByClass(String html, String className) {
    final open = RegExp(
      '<span\\b[^>]*class="(?:[^"]*\\s)?$className(?:\\s[^"]*)?"[^>]*>',
      caseSensitive: false,
    ).firstMatch(html);
    if (open == null) return null;
    final close = _balancedClose(html, open.end, 'span');
    if (close == null) return html.substring(open.end);
    return html.substring(open.end, close.$1);
  }

  static final _signaturePattern = RegExp(
    r'<div[^>]*class="sf-signature-name"[^>]*>([\s\S]*?)</div>\s*'
    r'<div[^>]*class="sf-signature-role"[^>]*>([\s\S]*?)</div>',
    caseSensitive: false,
  );

  /// Uma linha `Função: Nome` por assinatura do documento.
  List<String> _signatures(String html) {
    return [
      for (final match in _signaturePattern.allMatches(html))
        if (_stripTags(match.group(1)!).isNotEmpty)
          [
            _stripTags(match.group(2)!),
            _stripTags(match.group(1)!),
          ].where((part) => part.isNotEmpty).join(': '),
    ];
  }

  String? _extractFirstGroup(String html, RegExp pattern) {
    final match = pattern.firstMatch(html);
    return match?.group(1);
  }

  String _stripTags(String html) {
    final noTags = html.replaceAll(RegExp(r'<[^>]+>'), ' ');
    return _decodeHtmlEntities(noTags).replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static final _entityPattern = RegExp(
    r'&(#[xX][0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos|nbsp);',
  );

  /// Decodifica entidades HTML comuns em uma única passada (sem dupla
  /// decodificação); o escape XML acontece depois, em [_xmlEscape].
  String _decodeHtmlEntities(String text) {
    return text.replaceAllMapped(_entityPattern, (m) {
      final name = m.group(1)!;
      switch (name) {
        case 'amp':
          return '&';
        case 'lt':
          return '<';
        case 'gt':
          return '>';
        case 'quot':
          return '"';
        case 'apos':
          return "'";
        case 'nbsp':
          return ' ';
      }
      final isHex = name.startsWith('#x') || name.startsWith('#X');
      final code = int.tryParse(
        name.substring(isHex ? 2 : 1),
        radix: isHex ? 16 : 10,
      );
      if (code == null || !_isValidXmlCodePoint(code)) return '';
      return String.fromCharCode(code);
    });
  }

  bool _isValidXmlCodePoint(int c) {
    return c == 0x9 ||
        c == 0xA ||
        c == 0xD ||
        (c >= 0x20 && c <= 0xD7FF) ||
        (c >= 0xE000 && c <= 0xFFFD) ||
        (c >= 0x10000 && c <= 0x10FFFF);
  }

  /// Caracteres de controle ilegais em XML 1.0 (o PowerPoint pede "reparar").
  static final _illegalXmlChars = RegExp(
    r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]',
  );

  /// Todo texto que entra no XML passa por aqui.
  String _xmlEscape(String value) {
    return value
        .replaceAll(_illegalXmlChars, '')
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }
}

class _PlacedPhoto {
  const _PlacedPhoto({required this.photo, required this.label});
  final ReportPhoto photo;
  final String label;
}

class _OpenGrid {
  _OpenGrid({required this.pair});
  final bool pair;
  _PlacedPhoto? pending;
}

class _SlideBody {
  const _SlideBody({
    required this.title,
    this.kicker = '',
    this.paragraphs = const [],
    this.image,
    this.imageCaption = '',
    this.image2,
    this.imageCaption2 = '',
    this.imageExt,
    this.kind = ReportPptxSlideKind.content,
    this.band,
  });
  final String title;
  final String kicker;
  final List<_Paragraph> paragraphs;
  final _SlideImage? image;
  final String imageCaption;
  final _SlideImage? image2;
  final String imageCaption2;
  final String? imageExt;
  final ReportPptxSlideKind kind;

  /// Só na capa: faixa do topo e selo do logo, iguais aos do PDF.
  final ReportPptxCoverBand? band;
}

class _Paragraph {
  const _Paragraph.plain(this.text) : label = '', value = '', isRow = false;
  const _Paragraph.row({required this.label, required this.value})
    : text = '',
      isRow = true;
  final String text;
  final String label;
  final String value;
  final bool isRow;
}

class _HtmlSection {
  const _HtmlSection({required this.title, required this.paragraphs});
  final String title;
  final List<_Paragraph> paragraphs;
}
