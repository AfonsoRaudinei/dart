import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import 'report_header_band.dart';

/// Layouts do shell Humanizado (`soloforte_report_shell.pptx`).
enum ReportPptxSlideKind {
  /// Capa: título central + subtítulo.
  cover,

  /// Abertura de seção.
  section,

  /// Título + corpo.
  content,

  /// Foto com legenda.
  photo,

  /// Encerramento (logo / capa).
  closing,
}

/// Foto editável de um slide (uma, ou duas lado a lado).
class ReportPptxShellImage {
  const ReportPptxShellImage({
    required this.bytes,
    this.ext = 'jpeg',
    this.width = 0,
    this.height = 0,
    this.caption = '',
  });

  final Uint8List bytes;
  final String ext;
  final int width;
  final int height;
  final String caption;
}

/// Um slide a materializar no shell OOXML.
class ReportPptxShellSlide {
  const ReportPptxShellSlide({
    required this.kind,
    required this.title,
    this.paragraphs = const [],
    this.images = const [],
    this.band,
    this.bandLogo,
  });

  final ReportPptxSlideKind kind;
  final String title;
  final List<String> paragraphs;
  final List<ReportPptxShellImage> images;

  /// Só na capa: faixa do topo, de ponta a ponta, igual à do PDF.
  final ReportPptxShellImage? band;

  /// Só na capa: logo do emissor num selo branco sobre a faixa.
  final ReportPptxShellImage? bandLogo;
}

/// Monta `.pptx` a partir do shell em asset + slides tipados.
class ReportPptxShellPacker {
  const ReportPptxShellPacker({required this.xmlEscape});

  final String Function(String) xmlEscape;

  static const _slideMime =
      'application/vnd.openxmlformats-officedocument.presentationml.slide+xml';

  static const _layoutByKind = <ReportPptxSlideKind, String>{
    ReportPptxSlideKind.cover: 'slideLayout1.xml',
    ReportPptxSlideKind.section: 'slideLayout3.xml',
    ReportPptxSlideKind.content: 'slideLayout2.xml',
    ReportPptxSlideKind.photo: 'slideLayout9.xml',
    ReportPptxSlideKind.closing: 'slideLayout9.xml',
  };

  /// Placeholder `pic` em `slideLayout9.xml` (EMU).
  static const _picPlaceholderOffX = 2387228;
  static const _picPlaceholderOffY = 612775;
  static const _picPlaceholderCx = 7307580;
  static const _picPlaceholderCy = 4114800;
  /// Nitidez mínima tolerada ao ampliar a foto no slide: 72 DPI (914400
  /// EMU/pol ÷ 72), não os 96 DPI antigos — mesmo ajuste de
  /// `report_pptx_programmatic_packer.dart`.
  static const _emuPerPixel = 12700;
  static const _pairGap = 182880;
  static const _pairCaptionH = 274320;

  /// Largura do slide do shell (`p:sldSz cx`). A faixa da capa ocupa toda a
  /// largura na proporção 1400 × 183 e termina antes do filete do título
  /// (y = 2 032 000 no `slideLayout1.xml`).
  static const _slideCx = 12188825;
  static const _bandCy = _slideCx * 183 ~/ 1400;

  /// Degradê cinza do shell Humanizado. O slide exportado fica branco.
  static const _grayShellBg =
      '<p:bg><p:bgPr><a:gradFill rotWithShape="1"><a:gsLst>'
      '<a:gs pos="0"><a:srgbClr val="F1F2F4"/></a:gs>'
      '<a:gs pos="55000"><a:srgbClr val="D9DCE0"/></a:gs>'
      '<a:gs pos="100000"><a:srgbClr val="C3C8CE"/></a:gs>'
      '</a:gsLst><a:lin ang="2700000" scaled="0"/></a:gradFill>'
      '<a:effectLst/></p:bgPr></p:bg>';
  static const _whiteBg =
      '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill>'
      '<a:effectLst/></p:bgPr></p:bg>';

  Uint8List packShell({
    required Uint8List shellZip,
    required List<ReportPptxShellSlide> slides,
  }) {
    final decoded = ZipDecoder().decodeBytes(shellZip);
  final archive = Archive();
    for (final file in decoded.files) {
      if (!file.isFile) continue;
      if (file.name.startsWith('ppt/slides/slide') ||
          file.name.startsWith('ppt/media/') ||
          file.name.startsWith('ppt/notesSlides/')) {
        continue;
      }
      if (file.name == 'ppt/presentation.xml' ||
          file.name == 'ppt/_rels/presentation.xml.rels' ||
          file.name == '[Content_Types].xml' ||
          file.name == 'docProps/app.xml') {
        continue;
      }
      var bytes = file.content as List<int>;
      if (file.name.endsWith('.xml') &&
          (file.name.contains('slideMaster') ||
              file.name.contains('slideLayout'))) {
        final xml = utf8.decode(bytes).replaceAll(_grayShellBg, _whiteBg);
        bytes = utf8.encode(xml);
      }
      archive.addFile(ArchiveFile.bytes(file.name, bytes));
    }

    var mediaIndex = 1;
    for (var i = 0; i < slides.length; i++) {
      final slide = slides[i];
      final slideNum = i + 1;
      final mediaNames = <String>[];
      String? addMedia(ReportPptxShellImage? image) {
        if (image == null || image.bytes.isEmpty) return null;
        final mediaName = 'image$mediaIndex.${image.ext}';
        archive.addFile(ArchiveFile.bytes('ppt/media/$mediaName', image.bytes));
        mediaNames.add(mediaName);
        mediaIndex++;
        // `_slideRelsXml` numera a mídia N como rId(N + 2).
        return 'rId${mediaNames.length + 1}';
      }

      for (final image in slide.images) {
        addMedia(image);
      }
      final layout = _layoutByKind[slide.kind]!;
      final hasImage = mediaNames.isNotEmpty;
      final isCover = slide.kind == ReportPptxSlideKind.cover;
      final bandRId = isCover ? addMedia(slide.band) : null;
      final bandLogoRId = bandRId != null ? addMedia(slide.bandLogo) : null;
      archive.addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide$slideNum.xml',
          utf8.encode(
            _slideXml(
              slide,
              hasImage: hasImage,
              bandRId: bandRId,
              bandLogoRId: bandLogoRId,
            ),
          ),
        ),
      );
      archive.addFile(
        ArchiveFile.bytes(
          'ppt/slides/_rels/slide$slideNum.xml.rels',
          utf8.encode(_slideRelsXml(layout, mediaNames)),
        ),
      );
    }

    archive.addFile(
      ArchiveFile.bytes(
        'ppt/presentation.xml',
        utf8.encode(_presentationXml(slides.length, decoded)),
      ),
    );
    archive.addFile(
      ArchiveFile.bytes(
        'ppt/_rels/presentation.xml.rels',
        utf8.encode(_presentationRelsXml(slides.length, decoded)),
      ),
    );
    archive.addFile(
      ArchiveFile.bytes(
        '[Content_Types].xml',
        utf8.encode(_contentTypesXml(slides.length, mediaIndex > 1, decoded)),
      ),
    );
    archive.addFile(
      ArchiveFile.bytes(
        'docProps/app.xml',
        utf8.encode(_appPropsXml(slides, decoded)),
      ),
    );

    final zip = ZipEncoder().encode(archive);
    return Uint8List.fromList(zip);
  }

  String _presentationXml(int slideCount, Archive shell) {
    final original = utf8.decode(
      shell.files.firstWhere((f) => f.name == 'ppt/presentation.xml').content
          as List<int>,
    );
    final firstSlideRId = _maxPresentationRId(shell) + 1;
    final sldIds = StringBuffer();
    for (var i = 0; i < slideCount; i++) {
      sldIds.writeln(
        '<p:sldId id="${256 + i}" r:id="rId${firstSlideRId + i}"/>',
      );
    }
    return _replaceSldIdLst(
      original,
      '<p:sldIdLst>\n$sldIds</p:sldIdLst>',
    );
  }

  String _replaceSldIdLst(String presentationXml, String replacement) {
    final withChildren = presentationXml.replaceFirst(
      RegExp(r'<p:sldIdLst[^>]*>.*?</p:sldIdLst>', dotAll: true),
      replacement,
    );
    if (withChildren != presentationXml) return withChildren;
    return presentationXml.replaceFirst(
      RegExp(r'<p:sldIdLst\s*/>'),
      replacement,
    );
  }

  String _appPropsXml(List<ReportPptxShellSlide> slides, Archive shell) {
    final slideCount = slides.length;
    var xml = utf8.decode(
      shell.files.firstWhere((f) => f.name == 'docProps/app.xml').content
          as List<int>,
    );
    final themeTitle = _themeTitleFromAppXml(xml);
    xml = xml.replaceFirst(
      RegExp(r'<Slides>\d+</Slides>'),
      '<Slides>$slideCount</Slides>',
    );
  xml = xml.replaceFirst(RegExp(r'<Notes>\d+</Notes>'), '<Notes>0</Notes>');

    final titlesOfParts = StringBuffer()
      ..writeln('<vt:lpstr>Arial</vt:lpstr>')
      ..writeln('<vt:lpstr>Calibri</vt:lpstr>')
      ..writeln('<vt:lpstr>${xmlEscape(themeTitle)}</vt:lpstr>');
    for (final slide in slides) {
      titlesOfParts.writeln('<vt:lpstr>${xmlEscape(slide.title)}</vt:lpstr>');
    }
    final partsCount = 3 + slideCount;
    xml = xml.replaceFirst(
      RegExp(r'<TitlesOfParts>.*?</TitlesOfParts>', dotAll: true),
      '<TitlesOfParts><vt:vector size="$partsCount" baseType="lpstr">\n'
          '$titlesOfParts</vt:vector></TitlesOfParts>',
    );

    final headingPairs =
        '<HeadingPairs><vt:vector size="6" baseType="variant">'
        '<vt:variant><vt:lpstr>Fontes usadas</vt:lpstr></vt:variant>'
        '<vt:variant><vt:i4>2</vt:i4></vt:variant>'
        '<vt:variant><vt:lpstr>Tema</vt:lpstr></vt:variant>'
        '<vt:variant><vt:i4>1</vt:i4></vt:variant>'
        '<vt:variant><vt:lpstr>Títulos de slides</vt:lpstr></vt:variant>'
        '<vt:variant><vt:i4>$slideCount</vt:i4></vt:variant>'
        '</vt:vector></HeadingPairs>';
    xml = xml.replaceFirst(
      RegExp(r'<HeadingPairs>.*?</HeadingPairs>', dotAll: true),
      headingPairs,
    );
    return xml;
  }

  String _themeTitleFromAppXml(String appXml) {
    final block = RegExp(
      r'<TitlesOfParts>.*?</TitlesOfParts>',
      dotAll: true,
    ).firstMatch(appXml);
    if (block == null) return 'Office Theme';
    final titles = RegExp(r'<vt:lpstr>([^<]*)</vt:lpstr>')
        .allMatches(block.group(0)!)
        .map((m) => m.group(1)!)
        .toList();
    if (titles.length >= 3) return titles[2];
    return 'Office Theme';
  }

  int _maxPresentationRId(Archive shell) {
    final rels = utf8.decode(
      shell.files
          .firstWhere((f) => f.name == 'ppt/_rels/presentation.xml.rels')
          .content as List<int>,
    );
    final matches = RegExp(r'Id="rId(\d+)"').allMatches(rels);
    var max = 0;
    for (final m in matches) {
      final n = int.tryParse(m.group(1) ?? '') ?? 0;
      if (n > max) max = n;
    }
    return max;
  }

  String _presentationRelsXml(int slideCount, Archive shell) {
    final rels = utf8.decode(
      shell.files
          .firstWhere((f) => f.name == 'ppt/_rels/presentation.xml.rels')
          .content as List<int>,
    );
    final insert = StringBuffer();
    var nextId = _maxPresentationRId(shell) + 1;
    for (var i = 0; i < slideCount; i++) {
      insert.writeln(
        '<Relationship Id="rId$nextId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>',
      );
      nextId++;
    }
    if (rels.contains('</Relationships>')) {
      return rels.replaceFirst('</Relationships>', '$insert</Relationships>');
    }
    return '$rels$insert';
  }

  String _contentTypesXml(int slideCount, bool hasMedia, Archive shell) {
    var xml = utf8.decode(
      shell.files.firstWhere((f) => f.name == '[Content_Types].xml').content
          as List<int>,
    );
    xml = xml.replaceAll(
      RegExp(
        r'<Override PartName="/ppt/slides/slide\d+\.xml"[^/]*/>',
      ),
      '',
    );
    final overrides = StringBuffer();
    for (var i = 1; i <= slideCount; i++) {
      overrides.writeln(
        '<Override PartName="/ppt/slides/slide$i.xml" ContentType="$_slideMime"/>',
      );
    }
  return xml.replaceFirst(
      '</Types>',
      '$overrides</Types>',
    );
  }

  String _slideRelsXml(String layout, List<String> mediaNames) {
    final b = StringBuffer()
      ..writeln(
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/$layout"/>',
      );
    for (var i = 0; i < mediaNames.length; i++) {
      b.writeln(
        '<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/${mediaNames[i]}"/>',
      );
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
$b</Relationships>''';
  }

  String _slideXml(
    ReportPptxShellSlide slide, {
    required bool hasImage,
    String? bandRId,
    String? bandLogoRId,
  }) {
    final shapes = StringBuffer()
      ..writeln(
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>',
      )
      ..writeln(
        '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>',
      );

    if (slide.kind == ReportPptxSlideKind.cover) {
      if (bandRId != null) {
        shapes.writeln(_coverBand(bandRId));
        final logo = slide.bandLogo;
        if (bandLogoRId != null && logo != null) {
          shapes.writeln(_coverBandLogo(bandLogoRId, logo));
        }
      }
      shapes.writeln(
        _titlePlaceholder(id: 2, type: 'ctrTitle', text: slide.title),
      );
      if (slide.paragraphs.isNotEmpty) {
        shapes.writeln(
          _titlePlaceholder(
            id: 3,
            type: 'subTitle',
            idx: 1,
            text: slide.paragraphs.join('\n'),
          ),
        );
      }
    } else if (slide.kind == ReportPptxSlideKind.section) {
      shapes.writeln(_titlePlaceholder(id: 2, type: 'title', text: slide.title));
      if (slide.paragraphs.isNotEmpty) {
        shapes.writeln(
          _bodyPlaceholder(id: 3, idx: 1, paragraphs: slide.paragraphs),
        );
      }
    } else if (slide.kind == ReportPptxSlideKind.photo ||
        slide.kind == ReportPptxSlideKind.closing) {
      shapes.writeln(_titlePlaceholder(id: 2, type: 'title', text: slide.title));
      if (slide.images.length >= 2) {
        shapes.writeln(_pairPictures(slide.images));
      } else if (hasImage) {
        final image = slide.images.first;
        shapes.writeln(
          _picPlaceholder(
            id: 3,
            idx: 1,
            imageWidth: image.width,
            imageHeight: image.height,
          ),
        );
      }
      if (slide.paragraphs.isNotEmpty) {
        shapes.writeln(
          _bodyPlaceholder(
            id: 4,
            idx: 2,
            paragraphs: slide.paragraphs,
            half: true,
          ),
        );
      }
    } else {
      shapes.writeln(_titlePlaceholder(id: 2, type: 'title', text: slide.title));
      if (slide.paragraphs.isNotEmpty) {
        shapes.writeln(
          _bodyPlaceholder(id: 3, idx: 1, paragraphs: slide.paragraphs),
        );
      }
    }

    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld>$_whiteBg<p:spTree>
$shapes
</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sld>''';
  }

  /// Faixa do topo da capa, de ponta a ponta. Imagem solta (não placeholder):
  /// o usuário troca ou move no PowerPoint como qualquer figura.
  String _coverBand(String rId) {
    return '<p:pic><p:nvPicPr><p:cNvPr id="30" name="Faixa do topo"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$_slideCx" cy="$_bandCy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>';
  }

  /// Selo branco arredondado com o logo do emissor, à esquerda da faixa —
  /// mesmas medidas (% da faixa, para o [logoScale] do usuário) do
  /// `.sf-banner-badge` do HTML.
  String _coverBandLogo(String rId, ReportPptxShellImage logo) {
    final geometry = ReportHeaderBand.logoGeometry(
      ReportHeaderBand.current.logoScale,
    );
    final badgeX = (_slideCx * geometry.leftFrac).round();
    final badgeY = (_bandCy * geometry.topFrac).round();
    final badgeH = (_bandCy * geometry.heightFrac).round();
    final padX = (_slideCx * geometry.padXFrac).round();
    final padY = (_bandCy * geometry.padYFrac).round();
    final maxLogoW = (_slideCx * geometry.maxWidthFrac).round() - 2 * padX;
    var logoH = badgeH - 2 * padY;
    var logoW = logo.width > 0 && logo.height > 0
        ? (logoH * logo.width / logo.height).round()
        : logoH;
    if (logoW > maxLogoW) {
      logoH = (logoH * maxLogoW / logoW).round();
      logoW = maxLogoW;
    }
    final badgeW = logoW + 2 * padX;
    final logoX = badgeX + padX;
    final logoY = badgeY + (badgeH - logoH) ~/ 2;
    return '<p:sp><p:nvSpPr><p:cNvPr id="31" name="Selo do logo"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$badgeX" y="$badgeY"/><a:ext cx="$badgeW" cy="$badgeH"/></a:xfrm>'
        '<a:prstGeom prst="roundRect"><a:avLst><a:gd name="adj" fmla="val 12000"/></a:avLst></a:prstGeom>'
        '<a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr>'
        '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="pt-BR"/></a:p></p:txBody></p:sp>\n'
        '<p:pic><p:nvPicPr><p:cNvPr id="32" name="Logo do emissor"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="$logoX" y="$logoY"/><a:ext cx="$logoW" cy="$logoH"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>';
  }

  /// Duas fotos da mesma grade, cada uma na sua metade, com a legenda embaixo.
  String _pairPictures(List<ReportPptxShellImage> images) {
    final colW = (_picPlaceholderCx - _pairGap) ~/ 2;
    final imgMaxH = _picPlaceholderCy - _pairCaptionH - 45720;
    final out = StringBuffer();
    for (var i = 0; i < 2; i++) {
      final image = images[i];
      final box = _fitImage(
        width: image.width,
        height: image.height,
        maxW: colW,
        maxH: imgMaxH,
      );
      final colX = _picPlaceholderOffX + i * (colW + _pairGap);
      final offX = colX + (colW - box.cx) ~/ 2;
      final offY = _picPlaceholderOffY + (imgMaxH - box.cy) ~/ 2;
      out.writeln(
        '<p:pic><p:nvPicPr><p:cNvPr id="${10 + i}" name="Picture ${i + 1}"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="rId${i + 2}"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="$offX" y="$offY"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>',
      );
      if (image.caption.isEmpty) continue;
      final capY = _picPlaceholderOffY + imgMaxH;
      out.writeln(
        '<p:sp><p:nvSpPr><p:cNvPr id="${20 + i}" name="Legenda ${i + 1}"/>'
        '<p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$colX" y="$capY"/><a:ext cx="$colW" cy="$_pairCaptionH"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" anchor="t"/>'
        '<a:lstStyle/><a:p><a:pPr algn="ctr"/>'
        '<a:r><a:rPr lang="pt-BR" sz="1400"><a:solidFill><a:srgbClr val="6E6E73"/></a:solidFill></a:rPr>'
        '<a:t>${xmlEscape(image.caption)}</a:t></a:r></a:p></p:txBody></p:sp>',
      );
    }
    return out.toString();
  }

  String _titlePlaceholder({
    required int id,
    required String type,
    required String text,
    int? idx,
  }) {
    final idxAttr = idx == null ? '' : ' idx="$idx"';
    final runs = _paragraphRuns([text], bold: type == 'ctrTitle' || type == 'title');
    return '''<p:sp>
<p:nvSpPr><p:cNvPr id="$id" name="Title $id"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="$type"$idxAttr/></p:nvPr></p:nvSpPr>
<p:spPr/>
<p:txBody><a:bodyPr/><a:lstStyle/>
$runs</p:txBody>
</p:sp>''';
  }

  String _bodyPlaceholder({
    required int id,
    required int idx,
    required List<String> paragraphs,
    bool half = false,
  }) {
    final sz = half ? ' sz="half"' : '';
    final runs = _paragraphRuns(paragraphs, bold: false);
    return '''<p:sp>
<p:nvSpPr><p:cNvPr id="$id" name="Content $id"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph type="body"$sz idx="$idx"/></p:nvPr></p:nvSpPr>
<p:spPr/>
<p:txBody><a:bodyPr/><a:lstStyle/>
$runs</p:txBody>
</p:sp>''';
  }

  String _picPlaceholder({
    required int id,
    required int idx,
    required int imageWidth,
    required int imageHeight,
  }) {
    final box = _fitImage(
      width: imageWidth,
      height: imageHeight,
      maxW: _picPlaceholderCx,
      maxH: _picPlaceholderCy,
    );
    final offX =
        _picPlaceholderOffX + (_picPlaceholderCx - box.cx) ~/ 2;
    final offY =
        _picPlaceholderOffY + (_picPlaceholderCy - box.cy) ~/ 2;
    return '''<p:pic>
<p:nvPicPr><p:cNvPr id="$id" name="Picture $id"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr><p:ph type="pic" idx="$idx"/></p:nvPr></p:nvPicPr>
<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>
<p:spPr><a:xfrm><a:off x="$offX" y="$offY"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm></p:spPr>
</p:pic>''';
  }

  ({int cx, int cy}) _fitImage({
    required int width,
    required int height,
    required int maxW,
    required int maxH,
  }) {
    if (width <= 0 || height <= 0) {
      final side = 320040;
      return (
        cx: side > maxW ? maxW : side,
        cy: side > maxH ? maxH : side,
      );
    }
    var fit = maxW / width;
    final byHeight = maxH / height;
    if (byHeight < fit) fit = byHeight;
    if (_emuPerPixel < fit) fit = _emuPerPixel.toDouble();
    final cx = (width * fit).round().clamp(1, maxW);
    final cy = (height * fit).round().clamp(1, maxH);
    return (cx: cx, cy: cy);
  }

  String _paragraphRuns(List<String> paragraphs, {required bool bold}) {
    final b = StringBuffer();
    for (final paragraph in paragraphs) {
      b.writeln(
        '<a:p><a:r><a:rPr lang="pt-BR"${bold ? ' b="1"' : ''}/><a:t>${xmlEscape(paragraph)}</a:t></a:r></a:p>',
      );
    }
    if (paragraphs.isEmpty) {
      b.writeln('<a:p><a:endParaRPr lang="pt-BR"/></a:p>');
    }
    return b.toString();
  }
}