import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../utils/app_logger.dart';
import 'report_photo_links.dart';
import 'relatorio_html_renderer.dart';

const _slidePhotoMaxDimension = 1024;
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
// Slide 16:9. Corpo termina acima do rodapé do master (logo + "SoloForte").
const int _slideWidth = 12192000;
const int _slideHeight = 6858000;
const int _slideMarginX = 457200;
const int _contentWidth = _slideWidth - (_slideMarginX * 2);
const int _fileteHeight = 76200;
const int _kickerY = 121920;
const int _kickerHeight = 320040;
const int _titleY = 457200;
const int _titleHeight = 502920;
const int _bodyY = 1005840;
const int _footerLogo = 320040;
const int _footerBottom = 152400;
const int _footerY = _slideHeight - _footerBottom - _footerLogo;
const int _contentBottom = _footerY - _footerBottom;
const int _bodyHeight = _contentBottom - _bodyY;
const int _pictureAreaY = _bodyY;
const int _pictureAreaHeight = _bodyHeight;
const int _emuPerPixel = 9525;
const int _tabPos = 3657600;
const int _titleSz = 2800;
const int _bodySz = 1800;
const int _kickerSz = 1400;
const int _footerSz = 1200;
const int _spcAft = 800;
const String _grpSpPr =
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
    '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';
const String _nvGrp =
    '<p:nvGrpSpPr><p:cNvPr id="1" name="Grupo 1"/><p:cNvGrpSpPr/><p:nvPr/>'
    '</p:nvGrpSpPr>$_grpSpPr';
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
/// crus rotulados como JPEG. Só reduz quando `max(w, h) > 1024`.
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
  final jpg = Uint8List.fromList(img.encodeJpg(output, quality: 78));
  return _SlideImage(bytes: jpg, width: output.width, height: output.height);
}

/// Gera `.pptx` (OOXML) a partir do HTML editorial de relatório.
class ReportPptxBuilder {
  const ReportPptxBuilder();
  static const _slideMime =
      'application/vnd.openxmlformats-officedocument.presentationml.slide+xml';
  static const _relsMime =
      'application/vnd.openxmlformats-package.relationships+xml';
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
    final textSlides = <_SlideBody>[];
    if (coverLines.isEmpty) {
      textSlides.add(
        _SlideBody(title: coverTitle, kicker: coverDocType),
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
          ),
        );
      }
    }
    final photoSlides = <_SlideBody>[];
    var mediaBytes = 0;
    var limitReached = false;
    var droppedByLimit = 0;
    for (final photo in photos) {
      if (limitReached || photoSlides.length >= kPptxMaxPhotos) {
        droppedByLimit++;
        continue;
      }
      final image = await _photoBytes(photo);
      if (image == null || image.bytes.isEmpty) continue;
      if (mediaBytes + image.bytes.length > kPptxMaxMediaBytes) {
        limitReached = true;
        droppedByLimit++;
        continue;
      }
      mediaBytes += image.bytes.length;
      photoSlides.add(
        _SlideBody(
          title: photo.caption ?? 'Foto ${photo.index + 1}',
          image: image,
          imageExt: 'jpeg',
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
        );
      } else {
        textSlides.add(
          _SlideBody(title: 'Fotos', paragraphs: [_Paragraph.plain(notice)]),
        );
      }
    }
    return _packArchive([...textSlides, ...photoSlides], logo);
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
      if (current.isNotEmpty &&
          currentLines + lines > kPptxSlideBodyMaxLines) {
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
  Uint8List _packArchive(List<_SlideBody> slides, _SlideImage logo) {
    final archive = Archive();
    final media = <int, _MediaEntry>{};
    var mediaIndex = 1;
    for (var i = 0; i < slides.length; i++) {
      final image = slides[i].image;
      if (image == null) continue;
      final ext = slides[i].imageExt ?? 'jpeg';
      media[i + 1] = _MediaEntry(
        name: 'image$mediaIndex.$ext',
        bytes: image.bytes,
      );
      mediaIndex++;
    }
    final logoName = 'image$mediaIndex.png';
    void addUtf8(String name, String xml) {
      archive.addFile(ArchiveFile.bytes(name, utf8.encode(xml)));
    }
    addUtf8(
      '[Content_Types].xml',
      _contentTypesXml(slides.length),
    );
    addUtf8('_rels/.rels', _packageRelsXml());
    addUtf8('docProps/core.xml', _corePropsXml());
    addUtf8('docProps/app.xml', _appPropsXml(slides.length));
    addUtf8('ppt/presentation.xml', _presentationXml(slides.length));
    addUtf8(
      'ppt/_rels/presentation.xml.rels',
      _presentationRelsXml(slides.length),
    );
    addUtf8('ppt/presProps.xml', _presPropsXml());
    addUtf8('ppt/viewProps.xml', _viewPropsXml());
    addUtf8('ppt/tableStyles.xml', _tableStylesXml());
    addUtf8('ppt/slideMasters/slideMaster1.xml', _slideMasterXml(logo));
    addUtf8(
      'ppt/slideMasters/_rels/slideMaster1.xml.rels',
      _slideMasterRelsXml(logoName),
    );
    addUtf8('ppt/slideLayouts/slideLayout1.xml', _slideLayoutXml());
    addUtf8(
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
      _slideLayoutRelsXml(),
    );
    addUtf8('ppt/theme/theme1.xml', _themeXml());
    for (var i = 0; i < slides.length; i++) {
      final slideNum = i + 1;
      final slide = slides[i];
      final relMedia = media[slideNum];
      addUtf8(
        'ppt/slides/slide$slideNum.xml',
        _slideXml(slide, relMedia != null),
      );
      addUtf8(
        'ppt/slides/_rels/slide$slideNum.xml.rels',
        _slideRelsXml(relMedia?.name),
      );
    }
    for (final entry in media.values) {
      archive.addFile(
        ArchiveFile.bytes('ppt/media/${entry.name}', entry.bytes),
      );
    }
    archive.addFile(ArchiveFile.bytes('ppt/media/$logoName', logo.bytes));
    final zip = ZipEncoder().encode(archive);
    return Uint8List.fromList(zip);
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
  String _contentTypesXml(int slideCount) {
    final lines = <String>[
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
      '<Default Extension="rels" ContentType="$_relsMime"/>',
      '<Default Extension="xml" ContentType="application/xml"/>',
      '<Default Extension="jpeg" ContentType="image/jpeg"/>',
      '<Default Extension="png" ContentType="image/png"/>',
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>',
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>',
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>',
      '<Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>',
      '<Override PartName="/ppt/viewProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.viewProps+xml"/>',
      '<Override PartName="/ppt/tableStyles.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.tableStyles+xml"/>',
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>',
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>',
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>',
      for (var i = 1; i <= slideCount; i++)
        '<Override PartName="/ppt/slides/slide$i.xml" ContentType="$_slideMime"/>',
      '</Types>',
    ];
    return lines.join('\n');
  }
  String _packageRelsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';
  }
  String _corePropsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
<dc:title>SoloForte</dc:title>
<dc:creator>SoloForte</dc:creator>
</cp:coreProperties>''';
  }
  String _appPropsXml(int slideCount) {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
<Application>SoloForte</Application>
<Slides>$slideCount</Slides>
</Properties>''';
  }
  String _presentationXml(int slideCount) {
    final sldIds = StringBuffer();
    for (var i = 0; i < slideCount; i++) {
      sldIds.writeln('<p:sldId id="${256 + i}" r:id="rId${i + 2}"/>');
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
<p:sldIdLst>
$sldIds
</p:sldIdLst>
<p:sldSz cx="$_slideWidth" cy="$_slideHeight" type="screen16x9"/>
<p:notesSz cx="6858000" cy="9144000"/>
</p:presentation>''';
  }
  String _presentationRelsXml(int slideCount) {
    final rels = StringBuffer()
      ..writeln('<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>');
    for (var i = 0; i < slideCount; i++) {
      rels.writeln('<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>');
    }
    const extras = ['presProps', 'viewProps', 'tableStyles'];
    final base = slideCount + 2;
    for (var i = 0; i < extras.length; i++) {
      final name = extras[i];
      rels.writeln('<Relationship Id="rId${base + i}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/$name" Target="$name.xml"/>');
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
        '$rels</Relationships>';
  }
  String _slideMasterRelsXml(String logoName) {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/$logoName"/>
</Relationships>''';
  }
  String _slideMasterXml(_SlideImage logo) {
    final box = _fit(
      width: logo.width,
      height: logo.height,
      maxW: _footerLogo,
      maxH: _footerLogo,
      capDpi: false,
    );
    final logoY = _footerY + (_footerLogo - box.cy) ~/ 2;
    final brandX = _slideWidth - _slideMarginX - 2743200;
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree>
$_nvGrp
<p:sp><p:nvSpPr><p:cNvPr id="2" name="Filete"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$_slideWidth" cy="$_fileteHeight"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="1428A0"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="pt-BR"/></a:p></p:txBody></p:sp>
<p:pic><p:nvPicPr><p:cNvPr id="3" name="Logo"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="rId3"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x="$_slideMarginX" y="$logoY"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>
<p:sp><p:nvSpPr><p:cNvPr id="4" name="Marca"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="$brandX" y="$_footerY"/><a:ext cx="2743200" cy="$_footerLogo"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr><p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" rtlCol="0" anchor="ctr"/><a:lstStyle/><a:p><a:pPr algn="r"/>${_run('SoloForte', size: _footerSz, bold: false, color: '6E6E73')}</a:p></p:txBody></p:sp>
</p:spTree></p:cSld>
<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
<p:txStyles>
<p:titleStyle><a:lvl1pPr algn="ctr" rtl="0" eaLnBrk="1" latinLnBrk="0" hangingPunct="1"><a:defRPr sz="4400" kern="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mj-lt"/><a:ea typeface="+mj-ea"/><a:cs typeface="+mj-cs"/></a:defRPr></a:lvl1pPr></p:titleStyle>
<p:bodyStyle><a:lvl1pPr marL="342900" marR="0" lvl="0" algn="l" defTabSz="914400" rtl="0" eaLnBrk="1" latinLnBrk="0" hangingPunct="1"><a:defRPr sz="3200" kern="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:defRPr></a:lvl1pPr></p:bodyStyle>
<p:otherStyle><a:defPPr lvl="0" algn="l"/><a:lvl1pPr marL="342900" marR="0" lvl="0" algn="l" defTabSz="914400" rtl="0" eaLnBrk="1" latinLnBrk="0" hangingPunct="1"><a:defRPr sz="1800" kern="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:defRPr></a:lvl1pPr></p:otherStyle>
</p:txStyles>
</p:sldMaster>''';
  }
  String _presPropsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentationPr xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:showPr loop="0" showNarration="0" showAnimation="1" useTimings="1"/>
</p:presentationPr>''';
  }
  String _viewPropsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<p:viewPr xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">\n'
        '<p:normalViewPr><p:restoredLeft sz="15620"/><p:restoredTop sz="94660"/></p:normalViewPr>\n'
        '<p:slideViewPr><p:cSldViewPr>'
        '<p:cViewPr><p:scale><a:sx n="100" d="100"/><a:sy n="100" d="100"/></p:scale><p:origin x="0" y="0"/></p:cViewPr>'
        '<p:guideLst/></p:cSldViewPr></p:slideViewPr>\n'
        '<p:notesTextViewPr/><p:gridSpacing cx="78028800" cy="78028800"/></p:viewPr>';
  }
  String _tableStylesXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:tblStyleLst xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" def="{5C22544A-7BC6-43B2-948B-7B34887676DD}"/>''';
  }
  String _slideLayoutRelsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
</Relationships>''';
  }
  String _slideLayoutXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="title" preserve="1">
<p:cSld name="Title"><p:spTree>$_nvGrp</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sldLayout>''';
  }
  String _themeXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="SoloForte">
<a:themeElements>
<a:clrScheme name="SoloForte"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="2C5564"/></a:dk2><a:lt2><a:srgbClr val="F5F5F7"/></a:lt2><a:accent1><a:srgbClr val="1428A0"/></a:accent1><a:accent2><a:srgbClr val="2C5564"/></a:accent2><a:accent3><a:srgbClr val="059669"/></a:accent3><a:accent4><a:srgbClr val="E8A317"/></a:accent4><a:accent5><a:srgbClr val="D93025"/></a:accent5><a:accent6><a:srgbClr val="6E6E73"/></a:accent6><a:hlink><a:srgbClr val="1428A0"/></a:hlink><a:folHlink><a:srgbClr val="2C5564"/></a:folHlink></a:clrScheme>
<a:fontScheme name="SoloForte"><a:majorFont><a:latin typeface="Calibri Light"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont><a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>
<a:fmtScheme name="SoloForte"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:gradFill rotWithShape="1"><a:gsLst><a:gs pos="0"><a:schemeClr val="phClr"><a:tint val="50000"/></a:schemeClr></a:gs><a:gs pos="100000"><a:schemeClr val="phClr"><a:shade val="10000"/></a:schemeClr></a:gs></a:gsLst><a:lin ang="5400000" scaled="0"/></a:gradFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst><a:outerShdw blurRad="40000" dist="20000" dir="5400000" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="38000"/></a:srgbClr></a:outerShdw></a:effectLst></a:effectStyle><a:effectStyle><a:effectLst><a:outerShdw blurRad="40000" dist="23000" dir="5400000" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="35000"/></a:srgbClr></a:outerShdw></a:effectLst></a:effectStyle><a:effectStyle><a:effectLst><a:outerShdw blurRad="40000" dist="23000" dir="5400000" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="35000"/></a:srgbClr></a:outerShdw></a:effectLst><a:scene3d><a:camera prst="orthographicFront"/><a:lightRig rig="threePt" dir="t"><a:rot lat="0" lon="0" rev="1200000"/></a:lightRig></a:scene3d><a:sp3d extrusionH="25400" contourW="12700" prstMaterial="plastic"/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:gradFill rotWithShape="1"><a:gsLst><a:gs pos="0"><a:schemeClr val="phClr"><a:tint val="40000"/></a:schemeClr></a:gs><a:gs pos="50000"><a:schemeClr val="phClr"><a:shade val="99000"/></a:schemeClr></a:gs><a:gs pos="100000"><a:schemeClr val="phClr"><a:shade val="20000"/></a:schemeClr></a:gs></a:gsLst><a:path path="circle"><a:fillToRect l="50000" t="-80000" r="50000" b="180000"/></a:path></a:gradFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme>
</a:themeElements>
</a:theme>''';
  }
  String _slideRelsXml(String? mediaName) {
    final rels = StringBuffer()
      ..writeln(
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>',
      );
    if (mediaName != null) {
      rels.writeln(
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/$mediaName"/>',
      );
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
$rels
</Relationships>''';
  }
  String _slideXml(_SlideBody slide, bool hasImage) {
    final kicker = slide.kicker.isEmpty
        ? ''
        : _textShape(id: 5, name: 'Tipo', x: _slideMarginX, y: _kickerY, cx: _contentWidth, cy: _kickerHeight, paragraphs: [_Paragraph.plain(slide.kicker)], bold: false, size: _kickerSz, color: '6E6E73');
    final titleShape = _textShape(id: 2, name: 'Text 2', x: _slideMarginX, y: _titleY, cx: _contentWidth, cy: _titleHeight, paragraphs: [_Paragraph.plain(slide.title)], bold: true, size: _titleSz, color: '2C5564');
    final bodyShape = slide.paragraphs.isEmpty
        ? ''
        : _textShape(id: 3, name: 'Text 3', x: _slideMarginX, y: _bodyY, cx: _contentWidth, cy: _bodyHeight, paragraphs: slide.paragraphs, bold: false, size: _bodySz, color: '1D1D1F');
    final imageShape = hasImage && slide.image != null
        ? _pictureShape(id: 4, rId: 'rId2', image: slide.image!)
        : '';
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">\n'
        '<p:cSld><p:spTree>\n$_nvGrp\n$kicker\n$titleShape\n$bodyShape\n$imageShape\n'
        '</p:spTree></p:cSld>\n<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>\n</p:sld>';
  }
  String _textShape({
    required int id,
    required String name,
    required int x,
    required int y,
    required int cx,
    required int cy,
    required List<_Paragraph> paragraphs,
    required bool bold,
    required int size,
    required String color,
  }) {
    final runs = paragraphs
        .map((p) => _paragraphXml(p, bold: bold, size: size, color: color))
        .join('\n');
    return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" rtlCol="0" anchor="t"/><a:lstStyle/>\n$runs\n</p:txBody></p:sp>';
  }
  String _paragraphXml(_Paragraph paragraph, {required bool bold, required int size, required String color}) {
    final spacing = '<a:pPr><a:spcAft><a:spcPts val="$_spcAft"/></a:spcAft>';
    if (paragraph.isRow) {
      return '<a:p>$spacing<a:tabLst><a:tab pos="$_tabPos" algn="l"/></a:tabLst></a:pPr>'
          '${_run(_xmlEscape(paragraph.label), size: size, bold: true, color: '2C5564')}'
          '${_run('&#9;', size: size, bold: false, color: '1D1D1F')}'
          '${_run(_xmlEscape(paragraph.value), size: size, bold: false, color: '1D1D1F')}</a:p>';
    }
    return '<a:p>$spacing</a:pPr>${_run(_xmlEscape(paragraph.text), size: size, bold: bold, color: color)}</a:p>';
  }
  String _run(
    String xmlText, {
    required int size,
    required bool bold,
    required String color,
  }) {
    return '<a:r><a:rPr lang="pt-BR" sz="$size" b="${bold ? 1 : 0}">'
        '<a:solidFill><a:srgbClr val="$color"/></a:solidFill>'
        '<a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/>'
        '</a:rPr><a:t xml:space="preserve">$xmlText</a:t></a:r>';
  }
  /// Ajusta a imagem à área útil (sem distorcer, sem ampliar além de 96 dpi).
  String _pictureShape({required int id, required String rId, required _SlideImage image}) {
    final box = _fit(width: image.width, height: image.height, maxW: _contentWidth, maxH: _pictureAreaHeight, capDpi: true);
    final x = _slideMarginX + (_contentWidth - box.cx) ~/ 2;
    final y = _pictureAreaY + (_pictureAreaHeight - box.cy) ~/ 2;
    return '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="Picture $id"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>';
  }
  _EmuBox _fit({required int width, required int height, required int maxW, required int maxH, required bool capDpi}) {
    if (width <= 0 || height <= 0) {
      final side = _footerLogo;
      return _EmuBox(side > maxW ? maxW : side, side > maxH ? maxH : side);
    }
    var fit = maxW / width;
    final byHeight = maxH / height;
    if (byHeight < fit) fit = byHeight;
    if (capDpi && _emuPerPixel < fit) fit = _emuPerPixel.toDouble();
    return _EmuBox((width * fit).round().clamp(1, maxW), (height * fit).round().clamp(1, maxH));
  }
}

class _SlideBody {
  const _SlideBody({
    required this.title,
    this.kicker = '',
    this.paragraphs = const [],
    this.image,
    this.imageExt,
  });
  final String title;
  final String kicker;
  final List<_Paragraph> paragraphs;
  final _SlideImage? image;
  final String? imageExt;
}

class _Paragraph {
  const _Paragraph.plain(this.text)
    : label = '',
      value = '',
      isRow = false;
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

class _EmuBox {
  const _EmuBox(this.cx, this.cy);
  final int cx;
  final int cy;
}

class _MediaEntry {
  const _MediaEntry({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}
