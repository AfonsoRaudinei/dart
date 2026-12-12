import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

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

/// Um slide a materializar no shell OOXML.
class ReportPptxShellSlide {
  const ReportPptxShellSlide({
    required this.kind,
    required this.title,
    this.paragraphs = const [],
    this.imageBytes,
    this.imageExt,
  });

  final ReportPptxSlideKind kind;
  final String title;
  final List<String> paragraphs;
  final Uint8List? imageBytes;
  final String? imageExt;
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
      archive.addFile(ArchiveFile.bytes(file.name, file.content as List<int>));
    }

    var mediaIndex = 1;
    for (var i = 0; i < slides.length; i++) {
      final slide = slides[i];
      final slideNum = i + 1;
      String? mediaName;
      if (slide.imageBytes != null && slide.imageBytes!.isNotEmpty) {
        final ext = slide.imageExt ?? 'jpeg';
        mediaName = 'image$mediaIndex.$ext';
        archive.addFile(
          ArchiveFile.bytes('ppt/media/$mediaName', slide.imageBytes!),
        );
        mediaIndex++;
      }
      final layout = _layoutByKind[slide.kind]!;
      final hasImage = mediaName != null;
      archive.addFile(
        ArchiveFile.bytes(
          'ppt/slides/slide$slideNum.xml',
          utf8.encode(_slideXml(slide, hasImage)),
        ),
      );
      archive.addFile(
        ArchiveFile.bytes(
          'ppt/slides/_rels/slide$slideNum.xml.rels',
          utf8.encode(_slideRelsXml(layout, mediaName)),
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
        utf8.encode(_appPropsXml(slides.length, decoded)),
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

  String _appPropsXml(int slideCount, Archive shell) {
    var xml = utf8.decode(
      shell.files.firstWhere((f) => f.name == 'docProps/app.xml').content
          as List<int>,
    );
    xml = xml.replaceFirst(
      RegExp(r'<Slides>\d+</Slides>'),
      '<Slides>$slideCount</Slides>',
    );
    xml = xml.replaceFirstMapped(
      RegExp(
        r'(<vt:lpstr>Títulos de slides</vt:lpstr></vt:variant><vt:variant><vt:i4>)\d+(</vt:i4>)',
      ),
      (m) => '${m[1]}$slideCount${m[2]}',
    );
    return xml;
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

  String _slideRelsXml(String layout, String? mediaName) {
    final b = StringBuffer()
      ..writeln(
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/$layout"/>',
      );
    if (mediaName != null) {
      b.writeln(
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/$mediaName"/>',
      );
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
$b</Relationships>''';
  }

  String _slideXml(ReportPptxShellSlide slide, bool hasImage) {
    final shapes = StringBuffer()
      ..writeln(
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>',
      )
      ..writeln(
        '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>',
      );

    if (slide.kind == ReportPptxSlideKind.cover) {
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
      if (hasImage) {
        shapes.writeln(_picPlaceholder(id: 3, idx: 1));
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
<p:cSld><p:spTree>
$shapes
</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sld>''';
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

  String _picPlaceholder({required int id, required int idx}) {
    return '''<p:pic>
<p:nvPicPr><p:cNvPr id="$id" name="Picture $id"/><p:cNvPicPr><a:spLocks noGrp="1"/></p:cNvPicPr><p:nvPr><p:ph type="pic" idx="$idx"/></p:nvPr></p:nvPicPr>
<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>
<p:spPr/>
</p:pic>''';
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