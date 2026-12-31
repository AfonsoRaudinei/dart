import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/report_footer_band.dart';
import 'package:soloforte_app/core/html_templates/visita_html_renderer.dart';

import '../../support/path_provider_test_bindings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installPathProviderTestBindings();

  final now = DateTime.utc(2026, 12, 30, 12);
  late Directory dir;
  late File art;

  setUp(() async {
    await initializeDateFormatting('pt_BR');
    dir = await Directory.systemTemp.createTemp('footer_band_');
    art = File('${dir.path}/rodape.jpg');
    final artImage = img.Image(width: 1076, height: 297);
    img.fill(artImage, color: img.ColorRgb8(10, 90, 140));
    await art.writeAsBytes(img.encodeJpg(artImage));
  });

  tearDown(() async {
    ReportFooterBand.configure(const ReportFooterBand());
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<String> renderVisit() {
    return VisitaHtmlRenderer.render(
      relatorio: {
        'id': 'rel-footer',
        'status': 'publicado',
        'title': 'Visita rodapé',
        'farmName': 'Fazenda Rodapé',
        'periodStart': now.toIso8601String(),
        'periodEnd': now.add(const Duration(hours: 1)).toIso8601String(),
        'customNotes': '',
        'ocorrencias': const [],
        'talhoes': const [],
        'monitoramentos': const [],
        'fotos': const <String>[],
        'publicacoesRefs': const <String>[],
      },
      agronomistNome: 'Agronomo Teste',
      clienteNome: 'Cliente Teste',
      publicacoesTitulos: const {},
    );
  }

  String footerOf(String html) {
    final start = html.indexOf('<footer class="sf-footer">');
    return html.substring(start, html.indexOf('</footer>', start));
  }

  test('sem arte própria: rodapé branco, logo dourado e texto', () async {
    final html = await renderVisit();
    final footer = footerOf(html);

    expect(footer, contains('class="sf-footer-qr sf-footer-qr--brand"'));
    expect(footer, contains('class="sf-footer-brand"'));
    expect(
      footer,
      contains(RegExp(r'class="sf-footer-brand-logo" src="data:image/png;base64,')),
    );
    expect(footer, contains('class="sf-footer-brand-text">Baixe o SoloForte'));
    expect(
      footer,
      contains('href="https://apps.apple.com/br/app/soloforte/id6759268985"'),
    );
    expect(footer, isNot(contains('sf-footer-art')));
  });

  test(
    'com arte própria: a arte entra acima da faixa fina de marca, que continua',
    () async {
      ReportFooterBand.configure(ReportFooterBand(artPath: art.path));
      final html = await renderVisit();
      final footer = footerOf(html);

      expect(footer, contains('class="sf-footer-stack"'));
      expect(
        footer,
        contains(RegExp(r'class="sf-footer-art" src="data:image/jpeg;base64,')),
      );
      expect(footer, contains('class="sf-footer-brand"'));
      expect(
        footer,
        contains(
          RegExp(r'class="sf-footer-brand-logo" src="data:image/png;base64,'),
        ),
      );
      expect(footer, contains('class="sf-footer-brand-text">Baixe o SoloForte'));
      // Art antes da faixa fina (empilhado).
      expect(
        footer.indexOf('sf-footer-art'),
        lessThan(footer.indexOf('sf-footer-brand')),
      );
      expect(
        footer,
        contains('href="https://apps.apple.com/br/app/soloforte/id6759268985"'),
      );
    },
  );

  test('ReportFooterBand.current reflete a última configuração', () {
    expect(const ReportFooterBand().hasCustomArt, isFalse);
    ReportFooterBand.configure(ReportFooterBand(artPath: art.path));
    expect(ReportFooterBand.current.hasCustomArt, isTrue);
    expect(ReportFooterBand.current.artPath, art.path);
  });
}
