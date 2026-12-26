import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/html_templates/report_pptx_builder.dart';
import 'package:xml/xml.dart';

import 'pptx_test_asset_bundle.dart';

String _pngDataUri(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(30, 140, 60));
  return 'data:image/png;base64,${base64Encode(img.encodePng(image))}';
}

String _htmlWithBody(String body, {String photos = ''}) =>
    '''
<html><body>
<h1 class="sf-title">Relatório</h1>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
$body
$photos
</main>
</body></html>
''';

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

List<String> _slideXmls(Archive archive) {
  final names =
      archive.files
          .map((f) => f.name)
          .where((n) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(n))
          .toList()
        ..sort((a, b) {
          int n(String s) =>
              int.parse(RegExp(r'(\d+)\.xml').firstMatch(s)![1]!);
          return n(a).compareTo(n(b));
        });
  return names.map((n) => _entry(archive, n)).toList();
}

String _placeholderText(String slideXml, {required String phType}) {
  final doc = XmlDocument.parse(slideXml);
  for (final node in doc.descendants.whereType<XmlElement>()) {
    if (node.name.local != 'ph') continue;
    if (node.getAttribute('type') != phType) continue;
    XmlElement? host = node.parent is XmlElement
        ? node.parent as XmlElement
        : null;
    while (host != null &&
        host.name.local != 'sp' &&
        host.name.local != 'pic') {
      final parent = host.parent;
      host = parent is XmlElement ? parent : null;
    }
    if (host == null) continue;
    return host
        .findAllElements('t')
        .where((t) => t.name.local == 't')
        .map((t) => t.innerText)
        .join();
  }
  return '';
}

String _bodyText(String slideXml) => _placeholderText(slideXml, phType: 'body');

String _subtitleText(String slideXml) =>
    _placeholderText(slideXml, phType: 'subTitle');

String _titleText(String slideXml) {
  final ctr = _placeholderText(slideXml, phType: 'ctrTitle');
  if (ctr.isNotEmpty) return ctr;
  return _placeholderText(slideXml, phType: 'title');
}

String _slidePlainText(String slideXml) => XmlDocument.parse(
  slideXml,
).findAllElements('a:t').map((t) => t.innerText).join();

String _slideCopyText(String slideXml) {
  final body = _bodyText(slideXml);
  if (body.isNotEmpty) return body;
  return _subtitleText(slideXml);
}

const _sampleHtml = '''
<!DOCTYPE html>
<html><body>
<header class="sf-letterhead">
<h1 class="sf-title">Ervas daninhas</h1>
<p class="sf-subtitle">Cliente · Fazenda · Talhão</p>
</header>
<main>
<section class="sf-section">
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
<p>Infestação moderada na borda do talhão.</p>
</section>
<section class="sf-section">
<h2 class="sf-section-title"><span class="sf-section-num"></span>Registro fotográfico</h2>
<img data-sf-photo="0" src="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==" alt="Foto 1">
</section>
</main>
</body></html>
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => registerPptxTestAssetBundle());

  tearDown(unregisterPptxTestAssetBundle);

  test(
    'slides ligados a placeholders do master (editáveis no PowerPoint)',
    () async {
      final archive = await _build(_sampleHtml);
      final slides = _slideXmls(archive);
      expect(slides, isNotEmpty);
      for (var i = 0; i < slides.length; i++) {
        final slideXml = slides[i];
        expect(
          slideXml,
          contains('<p:ph'),
          reason:
              'slide ${i + 1} deve usar placeholder do layout, não caixa solta',
        );
        expect(slideXml, isNot(contains('txBox="1"')));
        final rels = _entry(archive, 'ppt/slides/_rels/slide${i + 1}.xml.rels');
        expect(rels, contains('slideLayouts/slideLayout'));
      }
    },
  );

  test('build retorna pptx com slides e mídia', () async {
    final bytes = await const ReportPptxBuilder().build(
      reportTitle: 'Ervas daninhas',
      html: _sampleHtml,
    );

    expect(bytes.length, greaterThan(500));

    final archive = ZipDecoder().decodeBytes(bytes);
    final slide1 = archive.files.where(
      (f) => f.name == 'ppt/slides/slide1.xml',
    );
    expect(slide1, isNotEmpty);

    final media = archive.files.where((f) => f.name.startsWith('ppt/media/'));
    expect(media.length, greaterThanOrEqualTo(1));
    expect(archive.files.any((f) => f.name == 'ppt/presentation.xml'), isTrue);
  });

  test('data URI malformado não derruba build() e a foto é ignorada', () async {
    const html = '''
<html><body>
<h1 class="sf-title">Relatório</h1>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
<p>Texto.</p>
<img data-sf-photo="0" src="data:image/png;base64,%%%não-é-base64%%%" alt="Foto 1">
</main>
</body></html>
''';
    final bytes = await const ReportPptxBuilder().build(
      reportTitle: 'Relatório',
      html: html,
    );

    final archive = ZipDecoder().decodeBytes(bytes);
    expect(archive.files.any((f) => f.name == 'ppt/slides/slide1.xml'), isTrue);
    // Só o logo (png) vira mídia; nenhuma foto jpeg.
    final media = archive.files
        .where((f) => f.name.startsWith('ppt/media/'))
        .map((f) => f.name)
        .toList();
    expect(media.where((n) => n.endsWith('.jpeg')), isEmpty);
  });

  test('entidades HTML são decodificadas antes do escape XML', () async {
    const html = '''
<html><body>
<h1 class="sf-title">Ervas &amp; <em>daninhas</em></h1>
<p class="sf-subtitle">Cliente&nbsp;A</p>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Pragas &amp; doenças</h2>
<p>Soja&nbsp;e milho &lt;ok&gt; &quot;x&quot; it&#39;s &#x27;y&#x27;.</p>
</main>
</body></html>
''';
    final bytes = await const ReportPptxBuilder().build(
      reportTitle: 'Ervas & daninhas',
      html: html,
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    String slideXml(int n) => utf8.decode(
      archive.files
              .firstWhere((f) => f.name == 'ppt/slides/slide$n.xml')
              .content
          as List<int>,
    );

    final cover = slideXml(1);
    expect(cover, contains('>Ervas &amp; daninhas</a:t>'));
    expect(cover, contains('Cliente A'));
    expect(cover, isNot(contains('&amp;amp;')));
    expect(cover, isNot(contains('<em>')));

    final section = slideXml(2);
    expect(section, contains('Pragas &amp; doenças'));
    expect(section, contains('Soja e milho &lt;ok&gt;'));
    expect(section, contains('it\'s'));
    expect(section, isNot(contains('&amp;amp;')));
    expect(section, isNot(contains('&amp;nbsp;')));
    expect(section, isNot(contains('&amp;lt;')));
  });

  test(
    'bytes que não são imagem não viram mídia e o pptx segue válido',
    () async {
      final junk = base64Encode(List<int>.generate(64, (i) => i));
      final archive = await _build(
        _htmlWithBody(
          '<p>Texto.</p>',
          photos:
              '<img data-sf-photo="0" src="data:image/jpeg;base64,$junk" alt="Foto 1">',
        ),
      );

      final media = archive.files
          .where((f) => f.name.startsWith('ppt/media/'))
          .map((f) => f.name)
          .toList();
      expect(media.where((n) => n.endsWith('.jpeg')), isEmpty);
      for (final xml in _slideXmls(archive)) {
        XmlDocument.parse(xml);
      }
      expect(
        archive.files.any((f) => f.name == 'ppt/presentation.xml'),
        isTrue,
      );
    },
  );

  test('imagem pequena não é ampliada', () async {
    final archive = await _build(
      _htmlWithBody(
        '<p>Texto.</p>',
        photos:
            '<img data-sf-photo="0" src="${_pngDataUri(100, 50)}" alt="Foto 1">',
      ),
    );
    final jpeg = archive.files.firstWhere(
      (f) => f.name.startsWith('ppt/media/') && f.name.endsWith('.jpeg'),
    );
    final decoded = img.decodeJpg(
      Uint8List.fromList(jpeg.content as List<int>),
    );
    expect(decoded, isNotNull);
    expect(decoded!.width, 100);
    expect(decoded.height, 50);
  });

  test(
    'foto de baixa resolução não fica presa ao teto antigo de 96 DPI',
    () async {
      final archive = await _build(
        _htmlWithBody(
          '<p>Texto.</p>',
          photos:
              '<img data-sf-photo="0" src="${_pngDataUri(200, 150)}" '
              'alt="Foto 1">',
        ),
      );
      final slideXml = _slideXmls(
        archive,
      ).firstWhere((xml) => xml.contains('<p:pic>'));
      final ext = XmlDocument.parse(
        slideXml,
      ).findAllElements('p:pic').first.findAllElements('a:ext').first;
      final cx = int.parse(ext.getAttribute('cx')!);

      // Teto antigo (96 DPI = 914400 EMU/pol ÷ 96): a mesma foto 200px de
      // largura jamais passaria de 200 * 9525 EMU.
      const oldCapEmuPerPixel = 9525;
      expect(cx, greaterThan(200 * oldCapEmuPerPixel));
    },
  );

  test('imagem grande é reduzida e mantém a proporção no slide', () async {
    final archive = await _build(
      _htmlWithBody(
        '<p>Texto.</p>',
        photos:
            '<img data-sf-photo="0" src="${_pngDataUri(2000, 1000)}" alt="Foto 1">',
      ),
    );
    final jpeg = archive.files.firstWhere(
      (f) => f.name.startsWith('ppt/media/') && f.name.endsWith('.jpeg'),
    );
    final decoded = img.decodeJpg(
      Uint8List.fromList(jpeg.content as List<int>),
    );
    expect(decoded!.width, 1440);
    expect(decoded.height, 720);

    final ratio = decoded.width / decoded.height;
    expect(ratio, closeTo(2.0, 0.01));
  });

  test('texto longo é dividido em vários slides dentro do limite', () async {
    final paragraphs = List.generate(
      12,
      (i) => '<p>${List.filled(70, 'palavra$i').join(' ')}</p>',
    ).join('\n');
    final archive = await _build(_htmlWithBody(paragraphs));
    final slides = _slideXmls(archive);

    final textSlides = slides
        .where((x) => _slidePlainText(x).contains('Descrição'))
        .toList();
    expect(textSlides.length, greaterThan(1));
    for (final slide in textSlides) {
      expect(
        _slideCopyText(slide).length,
        lessThanOrEqualTo(kPptxSlideBodyMaxChars),
      );
    }
    expect(_slidePlainText(textSlides.first), startsWith('Descrição'));
    expect(_slidePlainText(textSlides[1]), contains('Descrição (2/'));
    expect(
      _slidePlainText(textSlides.last),
      contains('(${textSlides.length}/${textSlides.length})'),
    );
  });

  test('parágrafo único maior que o limite é quebrado por palavra', () async {
    final single = '<p>${List.filled(1500, 'abc').join(' ')}</p>';
    final archive = await _build(_htmlWithBody(single));
    final textSlides = _slideXmls(
      archive,
    ).where((x) => _slidePlainText(x).contains('Descrição')).toList();
    expect(textSlides.length, greaterThan(1));
    var words = 0;
    for (final slide in textSlides) {
      final plain = _slidePlainText(slide);
      words += RegExp('abc').allMatches(plain).length;
    }
    expect(words, 1500);
  });

  test('subtítulo longo da capa gera vários slides com sufixo (2/n)', () async {
    final subtitle = List.filled(3000, 'x').join(' ');
    final html =
        '''
<html><body>
<h1 class="sf-title">Relatório</h1>
<p class="sf-subtitle">$subtitle</p>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Descrição</h2>
<p>Corpo.</p>
</main>
</body></html>
''';
    final archive = await _build(html);
    final slides = _slideXmls(archive);

    final coverSlides = slides.where((x) {
      final t = _slidePlainText(x);
      return t.contains('Relatório') &&
          !t.contains('Descrição') &&
          !t.contains('SoloForte');
    }).toList();
    expect(coverSlides.length, greaterThan(1));
    expect(_slidePlainText(coverSlides.first), startsWith('Relatório'));
    final total = coverSlides.length;
    expect(_slidePlainText(coverSlides[1]), contains('Relatório (2/$total)'));
    for (final slide in coverSlides) {
      expect(
        _slideCopyText(slide).length,
        lessThanOrEqualTo(kPptxSlideBodyMaxChars),
      );
    }
  });

  test(
    'fotos após o teto não viram jpeg extra e o aviso bate com o HTML',
    () async {
      const extra = 3;
      final uri = _pngDataUri(1, 1);
      final photos = List.generate(
        kPptxMaxPhotos + extra,
        (i) => '<img data-sf-photo="$i" src="$uri" alt="Foto ${i + 1}">',
      ).join('\n');
      final html = _htmlWithBody('<p>Texto.</p>', photos: photos);
      final figureCount = RegExp(
        r'<figure',
        caseSensitive: false,
      ).allMatches(html).length;

      final archive = await _build(html);
      final jpegs = archive.files.where(
        (f) => f.name.startsWith('ppt/media/') && f.name.endsWith('.jpeg'),
      );
      expect(jpegs.length, kPptxMaxPhotos);
      expect(figureCount, 0);

      final slides = _slideXmls(archive);
      final notice = '+$extra fotos não incluídas (limite do arquivo)';
      expect(
        slides.where((x) => _slidePlainText(x).contains(notice)).length,
        1,
      );
    },
  );

  test(
    'acima do teto de fotos só entram kPptxMaxPhotos e há aviso factual',
    () async {
      const extra = 5;
      final uri = _pngDataUri(1, 1);
      final photos = List.generate(
        kPptxMaxPhotos + extra,
        (i) => '<img data-sf-photo="$i" src="$uri" alt="Foto ${i + 1}">',
      ).join('\n');
      final archive = await _build(
        _htmlWithBody('<p>Texto.</p>', photos: photos),
      );

      final jpegs = archive.files.where(
        (f) => f.name.startsWith('ppt/media/') && f.name.endsWith('.jpeg'),
      );
      expect(jpegs.length, kPptxMaxPhotos);

      final slides = _slideXmls(archive);
      final notice = '+$extra fotos não incluídas (limite do arquivo)';
      final withNotice = slides.where(
        (x) => _slidePlainText(x).contains(notice),
      );
      expect(withNotice.length, 1);
      // Último slide de texto: o aviso fica antes dos slides de foto.
      final noticeIndex = slides.indexOf(withNotice.single);
      final firstPhoto = slides.indexWhere((x) => x.contains('<p:pic>'));
      expect(noticeIndex, lessThan(firstPhoto));
      for (final xml in slides) {
        XmlDocument.parse(xml);
      }
    },
  );

  test('ficha sf-row aparece no corpo do slide', () async {
    final archive = await _build(
      _htmlWithBody(
        '<div class="sf-row"><span class="sf-row-label">Cultivar</span>'
        '<span class="sf-row-value">Olimpo</span></div>',
      ),
    );
    final section = _slideXmls(
      archive,
    ).firstWhere((x) => _slidePlainText(x).contains('Cultivar'));
    final plain = _slidePlainText(section);
    expect(plain, contains('Cultivar'));
    expect(plain, contains('Olimpo'));
  });

  test(
    'primeira página de seção com corpo usa layout de conteúdo (slideLayout2)',
    () async {
      final archive = await _build(_sampleHtml);
      final slides = _slideXmls(archive);
      final descIndex = slides.indexWhere((x) {
        final plain = _slidePlainText(x);
        return plain.contains('Descrição') && plain.contains('Infestação');
      });
      expect(descIndex, greaterThan(-1));
      final rels = _entry(
        archive,
        'ppt/slides/_rels/slide${descIndex + 1}.xml.rels',
      );
      expect(rels, contains('slideLayouts/slideLayout2.xml'));
      expect(rels, isNot(contains('slideLayout3.xml')));
    },
  );

  test(
    'shell Humanizado inclui slide de encerramento com logo em mídia',
    () async {
      final archive = await _build(_sampleHtml);
      final slides = _slideXmls(archive);
      expect(
        slides.any((x) => _slidePlainText(x).contains('SoloForte')),
        isTrue,
      );
      expect(
        archive.files.any(
          (f) => f.name.startsWith('ppt/media/') && f.name.endsWith('.png'),
        ),
        isTrue,
      );
      expect(slides.any((x) => x.contains('<p:pic>')), isTrue);
    },
  );

  group('fallback programático (sem shell Humanizado)', () {
    setUp(() => registerPptxTestAssetBundle(includeShell: false));

    test('texto longo no fallback não usa normAutofit', () async {
      final paragraphs = List.generate(
        12,
        (i) => '<p>${List.filled(70, 'palavra$i').join(' ')}</p>',
      ).join('\n');
      final archive = await _build(_htmlWithBody(paragraphs));
      final textSlides = _slideXmls(
        archive,
      ).where((x) => _slidePlainText(x).contains('Descrição')).toList();
      expect(textSlides.length, greaterThan(1));
      for (final slide in textSlides) {
        expect(slide, isNot(contains('normAutofit')));
        expect(slide, contains('sz="1800"'));
      }
    });

    test('ficha sf-row separa rótulo e valor em corridas com tab', () async {
      final archive = await _build(
        _htmlWithBody(
          '<div class="sf-row"><span class="sf-row-label">Cultivar</span>'
          '<span class="sf-row-value">Olimpo</span></div>',
        ),
      );
      final section = _slideXmls(
        archive,
      ).firstWhere((x) => _slidePlainText(x).contains('Descrição'));
      expect(section, contains('&#9;'));
    });

    test('logo fica no master e fotos continuam p:pic', () async {
      final archive = await _build(_sampleHtml);
      final slides = _slideXmls(archive);
      expect(slides.any((x) => _titleText(x) == 'SoloForte'), isFalse);
      final masterRels = _entry(
        archive,
        'ppt/slideMasters/_rels/slideMaster1.xml.rels',
      );
      expect(masterRels, contains('relationships/image'));
      final master = _entry(archive, 'ppt/slideMasters/slideMaster1.xml');
      expect(master, contains('r:embed'));
      expect(slides.any((x) => x.contains('<p:pic>')), isTrue);
    });
  });

  test('fundo do slide é branco', () async {
    final archive = await _build(_sampleHtml);
    for (final xml in _slideXmls(archive)) {
      expect(xml, contains('srgbClr val="FFFFFF"'));
      expect(xml, isNot(contains('F1F2F4')));
    }
    final master = _entry(archive, 'ppt/slideMasters/slideMaster1.xml');
    expect(master, contains('srgbClr val="FFFFFF"'));
    expect(master, isNot(contains('F1F2F4')));
  });

  test('fotos da mesma grade ficam lado a lado no mesmo slide', () async {
    final html = _htmlWithBody('''
<div class="sf-figure-grid mk-compare">
  <figure class="sf-figure">
    <img data-sf-photo="0" src="${_pngDataUri(80, 60)}" alt="Foto antes">
    <figcaption>Antes</figcaption>
  </figure>
  <figure class="sf-figure">
    <img data-sf-photo="1" src="${_pngDataUri(80, 60)}" alt="Foto depois">
    <figcaption>Depois</figcaption>
  </figure>
</div>
''');
    final archive = await _build(html);
    final pair = _slideXmls(
      archive,
    ).singleWhere((xml) => '<p:pic>'.allMatches(xml).length == 2);
    expect(_slidePlainText(pair), contains('Antes'));
    expect(_slidePlainText(pair), contains('Depois'));
    final pics = XmlDocument.parse(pair).findAllElements('p:pic').toList();
    final left = int.parse(
      pics[0].findAllElements('a:off').first.getAttribute('x')!,
    );
    final right = int.parse(
      pics[1].findAllElements('a:off').first.getAttribute('x')!,
    );
    expect(left, lessThan(right));
    expect(pair, contains('srgbClr val="FFFFFF"'));
  });

  test('foto ímpar da grade fica sozinha e uma-foto não emparelha', () async {
    final uri = _pngDataUri(40, 30);
    final html = _htmlWithBody('''
<div class="sf-figure-grid">
  <figure class="sf-figure"><img data-sf-photo="0" src="$uri" alt="A"></figure>
  <figure class="sf-figure"><img data-sf-photo="1" src="$uri" alt="B"></figure>
  <figure class="sf-figure"><img data-sf-photo="2" src="$uri" alt="C"></figure>
</div>
<div class="sf-figure-grid uma-foto">
  <figure class="sf-figure"><img data-sf-photo="3" src="$uri" alt="Sozinha"></figure>
</div>
''');
    final archive = await _build(html);
    final slides = _slideXmls(archive);
    final paired = slides.where((xml) => '<p:pic>'.allMatches(xml).length == 2);
    final alone = slides.where(
      (xml) =>
          xml.contains('<p:ph type="pic"') &&
          (_slidePlainText(xml).contains('C') ||
              _slidePlainText(xml).contains('Sozinha')),
    );
    expect(paired.length, 1);
    expect(_slidePlainText(paired.single), contains('A'));
    expect(_slidePlainText(paired.single), contains('B'));
    expect(alone.length, 2);
  });

  test('caracteres de controle ilegais em XML são removidos', () async {
    const html = '''
<html><body>
<h1 class="sf-title">Título\u0001 ok</h1>
<p class="sf-subtitle">Contexto\u000B aqui\uFFFE</p>
<main>
<h2 class="sf-section-title"><span class="sf-section-num"></span>Seção\u0008 A</h2>
<p>Texto\u0001 com\u000B controle\u001F e \u0009tab.</p>
</main>
</body></html>
''';
    final archive = await _build(html);
    final slides = _slideXmls(archive);
    final illegal = RegExp(
      r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]',
    );
    for (final xml in slides) {
      expect(illegal.hasMatch(xml), isFalse);
      XmlDocument.parse(xml);
    }
    expect(slides.first, contains('Título ok'));
    expect(slides.any((s) => _slidePlainText(s).contains('Texto com')), isTrue);
  });
}
