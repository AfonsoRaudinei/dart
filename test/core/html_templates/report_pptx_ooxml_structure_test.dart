import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/html_templates/report_pptx_builder.dart';
import 'package:xml/xml.dart';

import 'pptx_package_integrity.dart';
import 'pptx_test_asset_bundle.dart';

String _pngDataUri(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(30, 140, 60));
  return 'data:image/png;base64,${base64Encode(img.encodePng(image))}';
}

const _minimalHtml = '''
<html><body>
<h1 class="sf-title">Relatório</h1>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
<p>Texto mínimo para estrutura OOXML.</p>
</main>
</body></html>
''';

Future<Uint8List> _buildMinimalPptx() async {
  return const ReportPptxBuilder().build(
    reportTitle: 'Relatório',
    html: _minimalHtml,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('shell Humanizado (padrão)', () {
    setUp(() => registerPptxTestAssetBundle());

    tearDown(unregisterPptxTestAssetBundle);

    test(
      'tamanho descomprimido no cabeçalho local bate com o conteúdo',
      () async {
        final zipBytes = await _buildMinimalPptx();
        final locals = parseZipLocalHeaders(zipBytes);
        expect(locals, isNotEmpty);
        for (final entry in locals) {
          expect(
            entry.uncompressedSizeInHeader,
            isNot(0),
            reason: 'entrada ${entry.name}: cabeçalho com uncompressedSize=0',
          );
          if (entry.compressionMethod == 0) {
            expect(
              entry.uncompressedSizeInHeader,
              entry.data.length,
              reason: 'stored ${entry.name}',
            );
            expect(
              entry.compressedSizeInHeader,
              entry.data.length,
              reason: 'stored ${entry.name}',
            );
          }
        }

        final archive = ZipDecoder().decodeBytes(zipBytes);
        for (final file in archive.files) {
          final len = (file.content as List<int>).length;
          expect(file.size, len, reason: 'ArchiveFile.size para ${file.name}');
        }
      },
    );

    test('primeiro local header do pacote está declarado no zip', () async {
      final zipBytes = await _buildMinimalPptx();
      final locals = parseZipLocalHeaders(zipBytes);
      expect(locals.first.name, anyOf('[Content_Types].xml', '_rels/.rels'));
    });

    test('[Content_Types].xml declara Defaults de imagem antes dos Overrides', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final xml = utf8.decode(
        archive.files.firstWhere((f) => f.name == '[Content_Types].xml').content
            as List<int>,
      );
      final defaultImage = xml.indexOf('Default Extension="jpeg"');
      final firstOverride = xml.indexOf('<Override PartName=');
      expect(defaultImage, greaterThan(-1));
      expect(firstOverride, greaterThan(-1));
      expect(defaultImage, lessThan(firstOverride));
    });

    test('[Content_Types].xml tem Overrides de docProps e partes ppt', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final xml = utf8.decode(
        archive.files.firstWhere((f) => f.name == '[Content_Types].xml').content
            as List<int>,
      );
      expect(xml, contains('PartName="/docProps/core.xml"'));
      expect(xml, contains('core-properties+xml'));
      expect(xml, contains('PartName="/docProps/app.xml"'));
      expect(xml, contains('extended-properties+xml'));
      expect(xml, contains('PartName="/ppt/presProps.xml"'));
      expect(xml, contains('presProps+xml'));
      expect(xml, contains('PartName="/ppt/viewProps.xml"'));
      expect(xml, contains('viewProps+xml'));
      expect(xml, contains('PartName="/ppt/tableStyles.xml"'));
      expect(xml, contains('tableStyles+xml'));
    });

    test('theme1.xml contém effectStyleLst e bgFillStyleLst', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final theme = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'ppt/theme/theme1.xml').content
            as List<int>,
      );
      expect(theme, contains('<a:effectStyleLst>'));
      expect(theme, contains('<a:bgFillStyleLst>'));
      final doc = XmlDocument.parse(theme);
      expect(
        doc.findAllElements('a:effectStyle').length,
        greaterThanOrEqualTo(3),
      );
      expect(doc.findAllElements('a:bgFillStyleLst').length, 1);
      expect(
        doc.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'fontScheme')
            .length,
        1,
      );
    });

    test('usa shell Humanizado com layouts de capa/conteúdo', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final slide1Rels = utf8.decode(
        archive.files
            .firstWhere((f) => f.name == 'ppt/slides/_rels/slide1.xml.rels')
            .content as List<int>,
      );
      expect(slide1Rels, contains('slideLayouts/slideLayout1.xml'));
    });

    test(
      'presentation.xml lista p:sldId alinhados às rels de slide do shell',
      () async {
        final zipBytes = await _buildMinimalPptx();
        final archive = ZipDecoder().decodeBytes(zipBytes);
        final slideParts = archive.files
            .where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name))
            .toList();
        final slideCount = slideParts.length;
        expect(slideCount, greaterThan(0));

        final presentation = utf8.decode(
          archive.files
                  .firstWhere((f) => f.name == 'ppt/presentation.xml')
                  .content
              as List<int>,
        );
        expect(presentation, isNot(contains('<p:sldIdLst/>')));
        final presDoc = XmlDocument.parse(presentation);
        final sldIds = presDoc.findAllElements('p:sldId').toList();
        expect(sldIds.length, slideCount);

        final rels = utf8.decode(
          archive.files
                  .firstWhere((f) => f.name == 'ppt/_rels/presentation.xml.rels')
                  .content
              as List<int>,
        );
        final relDoc = XmlDocument.parse(rels);
        final slideRelIds = relDoc
            .findAllElements('Relationship')
            .where(
              (e) =>
                  e.getAttribute('Type')?.endsWith('/slide') ?? false,
            )
            .map((e) => e.getAttribute('Id'))
            .whereType<String>()
            .toSet();
        expect(slideRelIds.length, slideCount);
        for (final node in sldIds) {
          expect(slideRelIds, contains(node.getAttribute('r:id')));
        }

        final app = utf8.decode(
          archive.files.firstWhere((f) => f.name == 'docProps/app.xml').content
              as List<int>,
        );
        expect(app, contains('<Slides>$slideCount</Slides>'));
        XmlDocument.parse(app);
      },
    );

    test(
      'docProps/app.xml: TitlesOfParts e HeadingPairs batem com o nº de slides',
      () async {
        final zipBytes = await _buildMinimalPptx();
        final archive = ZipDecoder().decodeBytes(zipBytes);
        final slideCount = archive.files
            .where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name))
            .length;
        final appXml = utf8.decode(
          archive.files.firstWhere((f) => f.name == 'docProps/app.xml').content
              as List<int>,
        );
        final app = XmlDocument.parse(appXml);
        final partsVector =
            app.findAllElements('TitlesOfParts').single.getElement('vt:vector')!;
        final partsSize = int.parse(partsVector.getAttribute('size')!);
        final partTitles = partsVector.findAllElements('vt:lpstr').length;
        expect(partsSize, slideCount + 3);
        expect(partTitles, partsSize);

        final headingVector =
            app.findAllElements('HeadingPairs').single.getElement('vt:vector')!;
        final counts = headingVector
            .findAllElements('vt:i4')
            .map((e) => int.parse(e.innerText))
            .toList();
        expect(counts, [2, 1, slideCount]);
        expect(counts.fold<int>(0, (a, b) => a + b), partsSize);

        expect(appXml, isNot(contains('Apresentação do PowerPoint')));
      },
    );

    test(
      'slide de foto mantém proporção no placeholder (shell layout 9)',
      () async {
        final uri = _pngDataUri(200, 100);
        final html = '''
<html><body>
<h1 class="sf-title">Relatório</h1>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
<p>Texto.</p>
<img data-sf-photo="0" src="$uri" alt="Foto paisagem">
</main>
</body></html>
''';
        final zipBytes = await const ReportPptxBuilder().build(
          reportTitle: 'Relatório',
          html: html,
        );
        final archive = ZipDecoder().decodeBytes(zipBytes);
        String? photoSlide;
        for (final file in archive.files) {
          if (!RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(file.name)) {
            continue;
          }
          final xml = utf8.decode(file.content as List<int>);
          if (xml.contains('<p:ph type="pic"')) {
            photoSlide = xml;
            break;
          }
        }
        expect(photoSlide, isNotNull);
        final slideXml = photoSlide!;
        expect(slideXml, contains('noChangeAspect="1"'));

        final doc = XmlDocument.parse(slideXml);
        final pic = doc.findAllElements('p:pic').single;
        final xfrm = pic.findAllElements('a:xfrm').single;
        final off = xfrm.getElement('a:off')!;
        final offX = int.parse(off.getAttribute('x')!);
        final offY = int.parse(off.getAttribute('y')!);
        const placeholderOffX = 2387228;
        const placeholderOffY = 612775;
        const placeholderCx = 7307580;
        const placeholderCy = 4114800;
        final ext = pic.findAllElements('a:ext').last;
        final cx = int.parse(ext.getAttribute('cx')!);
        final cy = int.parse(ext.getAttribute('cy')!);
        expect(cx, lessThan(placeholderCx));
        expect(cy, lessThan(placeholderCy));
        expect(cx / cy, closeTo(2.0, 0.02));
        expect(offX, placeholderOffX + (placeholderCx - cx) ~/ 2);
        expect(offY, placeholderOffY + (placeholderCy - cy) ~/ 2);
        expect(offX, greaterThan(placeholderOffX));
        expect(offY, greaterThan(placeholderOffY));
      },
    );

    test('slides incluem p:clrMapOvr', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final slide = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'ppt/slides/slide1.xml').content
            as List<int>,
      );
      expect(slide, contains('<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'));
    });

    test('presProps, viewProps e tableStyles existem no pacote', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      expect(archive.files.any((f) => f.name == 'ppt/presProps.xml'), isTrue);
      expect(archive.files.any((f) => f.name == 'ppt/viewProps.xml'), isTrue);
      expect(archive.files.any((f) => f.name == 'ppt/tableStyles.xml'), isTrue);

      final presProps = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'ppt/presProps.xml').content
            as List<int>,
      );
      expect(presProps, isNot(contains('needle=')));
      expect(
        presProps.contains('<p:showPr') ||
            presProps.contains('<p:presentationPr'),
        isTrue,
        reason: 'shell Humanizado ou builder programático',
      );
      XmlDocument.parse(presProps);
    });

    test('slideMaster1.xml contém txStyles', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final master = utf8.decode(
        archive.files
                .firstWhere((f) => f.name == 'ppt/slideMasters/slideMaster1.xml')
                .content
            as List<int>,
      );
      expect(master, contains('<p:txStyles>'));
      expect(master, contains('<p:titleStyle>'));
      expect(master, contains('<p:bodyStyle>'));
      expect(master, contains('<p:otherStyle>'));
      XmlDocument.parse(master);
    });

    test(
      'presentation.xml.rels inclui presProps, viewProps e tableStyles',
      () async {
        final zipBytes = await _buildMinimalPptx();
        final archive = ZipDecoder().decodeBytes(zipBytes);
        final rels = utf8.decode(
          archive.files
                  .firstWhere((f) => f.name == 'ppt/_rels/presentation.xml.rels')
                  .content
              as List<int>,
        );
        final doc = XmlDocument.parse(rels);
        final types = doc
            .findAllElements('Relationship')
            .map((e) => e.getAttribute('Type'))
            .whereType<String>()
            .toList();
        expect(types.any((t) => t.endsWith('/presProps')), isTrue, reason: rels);
        expect(types.any((t) => t.endsWith('/viewProps')), isTrue);
        expect(types.any((t) => t.endsWith('/tableStyles')), isTrue);

        final ids =
            doc
                .findAllElements('Relationship')
                .map(
                  (e) => int.parse(
                    RegExp(
                      r'rId(\d+)',
                    ).firstMatch(e.getAttribute('Id')!)!.group(1)!,
                  ),
                )
                .toList()
              ..sort();
        expect(ids.first, 1);
        expect(ids.contains(ids.last - 2), isTrue);
      },
    );

    test('todos os .xml e .rels são XML bem-formado', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      for (final file in archive.files) {
        if (!file.name.endsWith('.xml') && !file.name.endsWith('.rels')) {
          continue;
        }
        final text = utf8.decode(file.content as List<int>);
        expect(() => XmlDocument.parse(text), returnsNormally, reason: file.name);
      }
    });
  });

  group('fallback programático OOXML (#747)', () {
    setUp(() => registerPptxTestAssetBundle(includeShell: false));

    tearDown(unregisterPptxTestAssetBundle);

    test('theme1.xml do builder programático', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final theme = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'ppt/theme/theme1.xml').content
            as List<int>,
      );
      expect(theme, contains('<a:ea'));
      expect(theme, contains('<a:cs'));
      expect(theme, isNot(contains('<a:blip')));
      expect(theme, contains('<a:ea typeface=""/>'));
      expect(theme, isNot(contains('<a:blip/>')));
      expect(theme, contains('<a:scene3d>'));
      expect(theme, contains('<a:sp3d'));
    });

    test('slides programáticos trazem typeface no corpo', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final slide = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'ppt/slides/slide1.xml').content
            as List<int>,
      );
      expect(slide, contains('typeface="+mn-lt"'));
    });

    test('slideMaster1.xml do builder programático', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final master = utf8.decode(
        archive.files
                .firstWhere((f) => f.name == 'ppt/slideMasters/slideMaster1.xml')
                .content
            as List<int>,
      );
      expect(master, contains('FFFFFF'));
      expect(master, contains('solidFill'));
      expect(master, contains('1428A0'));
      expect(master, contains('SoloForte'));
      final masterRels = utf8.decode(
        archive.files
                .firstWhere(
                  (f) => f.name == 'ppt/slideMasters/_rels/slideMaster1.xml.rels',
                )
                .content
            as List<int>,
      );
      expect(masterRels, contains('relationships/image'));
    });

    test('viewProps, grpSpPr e presentation passam no esquema 16:9', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      String part(String name) => utf8.decode(
        archive.files.firstWhere((f) => f.name == name).content as List<int>,
      );

      final view = part('ppt/viewProps.xml');
      expect(view, contains('<p:scale>'));
      expect(view, contains('<p:origin'));
      expect(view, isNot(contains('var="1"')));
      XmlDocument.parse(view);

      final slide1 = part('ppt/slides/slide1.xml');
      expect(slide1, contains('<a:xfrm>'));
      expect(slide1, contains('<a:chOff'));
      expect(slide1, contains('<a:chExt'));
      XmlDocument.parse(slide1);

      final presentation = part('ppt/presentation.xml');
      expect(presentation, isNot(contains('saveSubsetFonts')));
      expect(presentation, contains('cx="12192000"'));
      expect(presentation, contains('screen16x9'));
      XmlDocument.parse(presentation);

      final types = part('[Content_Types].xml');
      final firstOverride = types.indexOf('<Override');
      expect(types.indexOf('Extension="png"'), lessThan(firstOverride));
      expect(types.indexOf('Extension="rels"'), lessThan(firstOverride));
      expect(slide1, contains('xml:space="preserve"'));
      expect(slide1, contains('lIns="0"'));
      expect(slide1, contains('<a:ln><a:noFill/></a:ln>'));
    });

    test('primeiro local header no binário é [Content_Types].xml', () async {
      final zipBytes = await _buildMinimalPptx();
      final locals = parseZipLocalHeaders(zipBytes);
      expect(locals.first.name, '[Content_Types].xml');
    });

    test('presProps programático sem needle', () async {
      final zipBytes = await _buildMinimalPptx();
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final presProps = utf8.decode(
        archive.files.firstWhere((f) => f.name == 'ppt/presProps.xml').content
            as List<int>,
      );
      expect(presProps, contains('<p:showPr loop="0"'));
    });
  });
}