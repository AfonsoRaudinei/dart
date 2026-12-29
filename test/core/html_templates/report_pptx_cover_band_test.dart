import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/html_templates/report_pptx_builder.dart';
import 'package:xml/xml.dart';

import 'pptx_package_integrity.dart';
import 'pptx_test_asset_bundle.dart';

String _dataUri({required int width, required int height, required bool png}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(40, 110, 60));
  final bytes = png ? img.encodePng(image) : img.encodeJpg(image);
  return 'data:image/${png ? 'png' : 'jpeg'};base64,${base64Encode(bytes)}';
}

String _html({String band = '', String body = ''}) =>
    '''
<!DOCTYPE html>
<html><body><div class="sf-doc">
$band
<header class="sf-letterhead">
<h1 class="sf-title">Mauricio Buffon</h1>
<p class="sf-subtitle">Spheric plus B · Monte do Carmo - TO</p>
</header>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
<p>Comparativo visual do produto.</p>
$body
</main>
</div></body></html>
''';

String _band({String? logo}) {
  final art = _dataUri(width: 1400, height: 183, png: false);
  final badge = logo == null
      ? ''
      : '<span class="sf-banner-badge"><img class="sf-banner-logo" '
            'src="$logo" alt=""></span>';
  return '<div class="sf-banner"><img class="sf-banner-img" src="$art" '
      'alt="" width="1400" height="183">$badge</div>';
}

Future<Archive> _build(String html) async {
  final bytes = await const ReportPptxBuilder().build(
    reportTitle: 'Relatório',
    html: html,
  );
  return ZipDecoder().decodeBytes(bytes);
}

String _entry(Archive archive, String name) => utf8.decode(
  archive.files.firstWhere((f) => f.name == name).content as List<int>,
);

XmlElement? _shapeNamed(String slideXml, String name) {
  final doc = XmlDocument.parse(slideXml);
  for (final node in doc.descendants.whereType<XmlElement>()) {
    if (node.name.local == 'cNvPr' && node.getAttribute('name') == name) {
      var host = node.parent;
      while (host is XmlElement &&
          host.name.local != 'pic' &&
          host.name.local != 'sp') {
        host = host.parent;
      }
      return host is XmlElement ? host : null;
    }
  }
  return null;
}

({int x, int y, int cx, int cy}) _frame(XmlElement shape) {
  final off = shape.descendants.whereType<XmlElement>().firstWhere(
    (e) => e.name.local == 'off',
  );
  final ext = shape.descendants.whereType<XmlElement>().firstWhere(
    (e) => e.name.local == 'ext',
  );
  return (
    x: int.parse(off.getAttribute('x')!),
    y: int.parse(off.getAttribute('y')!),
    cx: int.parse(ext.getAttribute('cx')!),
    cy: int.parse(ext.getAttribute('cy')!),
  );
}

String _embed(XmlElement pic) => pic.descendants
    .whereType<XmlElement>()
    .firstWhere((e) => e.name.local == 'blip')
    .getAttribute('r:embed')!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(registerPptxTestAssetBundle);
  tearDown(unregisterPptxTestAssetBundle);

  test('capa traz a faixa do HTML de ponta a ponta no topo', () async {
    final archive = await _build(_html(band: _band()));
    assertPptxPackageIntegrity(archive);

    final cover = _entry(archive, 'ppt/slides/slide1.xml');
    final band = _shapeNamed(cover, 'Faixa do topo');
    expect(band, isNotNull);
    final frame = _frame(band!);
    expect(frame.x, 0);
    expect(frame.y, 0);
    expect(frame.cx, 12188825);
    // Proporção 1400 × 183 e acima do filete do título (y = 2 032 000).
    expect(frame.cy, 12188825 * 183 ~/ 1400);
    expect(frame.cy, lessThan(2032000));
    expect(_shapeNamed(cover, 'Selo do logo'), isNull);

    final rels = _entry(archive, 'ppt/slides/_rels/slide1.xml.rels');
    final target = RegExp(
      'Id="${_embed(band)}"[^>]*Target="\\.\\./media/(image\\d+\\.jpeg)"',
    ).firstMatch(rels);
    expect(target, isNotNull, reason: rels);
    expect(
      archive.files.any((f) => f.name == 'ppt/media/${target!.group(1)}'),
      isTrue,
    );
  });

  test('selo branco com o logo fica à esquerda, dentro da faixa', () async {
    final logo = _dataUri(width: 400, height: 200, png: true);
    final archive = await _build(_html(band: _band(logo: logo)));
    assertPptxPackageIntegrity(archive);

    final cover = _entry(archive, 'ppt/slides/slide1.xml');
    final band = _frame(_shapeNamed(cover, 'Faixa do topo')!);
    final badgeShape = _shapeNamed(cover, 'Selo do logo')!;
    final badge = _frame(badgeShape);
    final logoPic = _shapeNamed(cover, 'Logo do emissor')!;
    final logoFrame = _frame(logoPic);

    expect(badgeShape.toXmlString(), contains('prst="roundRect"'));
    expect(badgeShape.toXmlString(), contains('<a:srgbClr val="FFFFFF"/>'));
    expect(badge.x, greaterThan(0));
    expect(badge.x, lessThan(band.cx ~/ 10));
    expect(badge.y, greaterThan(0));
    expect(badge.y + badge.cy, lessThan(band.cy));
    // Logo dentro do selo e com a proporção original (2:1).
    expect(logoFrame.x, greaterThan(badge.x));
    expect(logoFrame.x + logoFrame.cx, lessThan(badge.x + badge.cx));
    expect(logoFrame.y, greaterThanOrEqualTo(badge.y));
    expect(logoFrame.y + logoFrame.cy, lessThanOrEqualTo(badge.y + badge.cy));
    expect(logoFrame.cx / logoFrame.cy, closeTo(2, 0.01));

    // Faixa desenhada antes do selo e do título (fica atrás).
    expect(
      cover.indexOf('name="Faixa do topo"'),
      lessThan(cover.indexOf('name="Selo do logo"')),
    );
    expect(
      cover.indexOf('name="Selo do logo"'),
      lessThan(cover.indexOf('type="ctrTitle"')),
    );

    final rels = _entry(archive, 'ppt/slides/_rels/slide1.xml.rels');
    expect(
      rels,
      contains(
        RegExp(
          'Id="${_embed(logoPic)}"[^>]*Target="\\.\\./media/image\\d+\\.png"',
        ),
      ),
    );
  });

  test('logo muito largo é limitado a 30% da largura do slide', () async {
    final logo = _dataUri(width: 2000, height: 100, png: true);
    final archive = await _build(_html(band: _band(logo: logo)));

    final cover = _entry(archive, 'ppt/slides/slide1.xml');
    final badge = _frame(_shapeNamed(cover, 'Selo do logo')!);
    final logoFrame = _frame(_shapeNamed(cover, 'Logo do emissor')!);
    expect(badge.cx, lessThanOrEqualTo((12188825 * 0.30).round()));
    expect(logoFrame.cx / logoFrame.cy, closeTo(20, 0.1));
  });

  test('HTML sem faixa gera capa sem faixa nem selo', () async {
    final archive = await _build(_html());
    assertPptxPackageIntegrity(archive);

    final cover = _entry(archive, 'ppt/slides/slide1.xml');
    expect(_shapeNamed(cover, 'Faixa do topo'), isNull);
    expect(_shapeNamed(cover, 'Selo do logo'), isNull);
  });

  test('faixa só entra na capa e não vira slide de foto', () async {
    final logo = _dataUri(width: 400, height: 200, png: true);
    final archive = await _build(_html(band: _band(logo: logo)));

    final slides = archive.files
        .where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name))
        .toList();
    slides.sort((a, b) {
      int n(String s) => int.parse(RegExp(r'(\d+)\.xml').firstMatch(s)![1]!);
      return n(a.name).compareTo(n(b.name));
    });
    var bands = 0;
    // O último é o encerramento, com o logo SoloForte.
    for (final slide in slides.take(slides.length - 1)) {
      final xml = utf8.decode(slide.content as List<int>);
      if (xml.contains('name="Faixa do topo"')) bands++;
      expect(xml, isNot(contains('name="Picture')), reason: slide.name);
    }
    expect(bands, 1);
    expect(
      _entry(archive, 'ppt/slides/slide${slides.length}.xml'),
      isNot(contains('name="Faixa do topo"')),
    );
  });
}
