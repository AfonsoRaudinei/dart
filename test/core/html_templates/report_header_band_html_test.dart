import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/relatorio_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/report_branding_access.dart';
import 'package:soloforte_app/core/html_templates/report_header_band.dart';
import 'package:soloforte_app/core/html_templates/visita_html_renderer.dart';

import '../../support/path_provider_test_bindings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installPathProviderTestBindings();

  final now = DateTime.utc(2026, 12, 29, 12);
  late Directory dir;
  late File logo;
  late File art;

  setUp(() async {
    // Plano pago: marca própria liberada (ADR-012, Adendo 3).
    ReportBrandingAccess.configure(allowed: true);
    await initializeDateFormatting('pt_BR');
    dir = await Directory.systemTemp.createTemp('header_band_');
    logo = File('${dir.path}/logo.png');
    final logoImage = img.Image(width: 256, height: 128);
    img.fill(logoImage, color: img.ColorRgb8(20, 40, 160));
    await logo.writeAsBytes(img.encodePng(logoImage));
    art = File('${dir.path}/arte.jpg');
    final artImage = img.Image(width: 2400, height: 314);
    img.fill(artImage, color: img.ColorRgb8(40, 110, 60));
    await art.writeAsBytes(img.encodeJpg(artImage));
  });

  tearDown(() async {
    ReportBrandingAccess.configure(allowed: false);
    ReportHeaderBand.configure(const ReportHeaderBand());
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<String> renderVisit({String? logoPath}) {
    return VisitaHtmlRenderer.render(
      relatorio: {
        'id': 'rel-band',
        'status': 'publicado',
        'title': 'Visita com faixa',
        'farmName': 'Fazenda Faixa',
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
      reportLogoPath: logoPath,
      consultantRole: 'Consultoria',
    );
  }

  Future<String> defaultBannerSrc() async {
    final bytes = await rootBundle.load(
      RelatorioHtmlRenderer.reportHeaderBannerAsset,
    );
    expect(bytes.lengthInBytes, greaterThan(0));
    return RelatorioHtmlRenderer.assetImageToBase64(
      RelatorioHtmlRenderer.reportHeaderBannerAsset,
    );
  }

  String bandOf(String html) {
    final start = html.indexOf('<div class="sf-banner');
    expect(start, greaterThanOrEqualTo(0), reason: 'faltou a faixa');
    final end = html.indexOf('<header class="sf-letterhead">', start);
    expect(end, greaterThan(start));
    return html.substring(start, end);
  }

  String letterheadOf(String html) {
    final start = html.indexOf('<header class="sf-letterhead">');
    final end = html.indexOf('</header>', start);
    return html.substring(start, end);
  }

  test('por padrão o logo vai num selo branco sobre a faixa laranja', () async {
    final html = await renderVisit(logoPath: logo.path);

    final band = bandOf(html);
    expect(band, startsWith('<div class="sf-banner">'));
    expect(band, contains(await defaultBannerSrc()));
    expect(
      band,
      contains(
        RegExp(
          r'<span class="sf-banner-badge" style="[^"]*height:62\.00%[^"]*">'
          r'<img class="sf-banner-logo" '
          r'src="data:image/png;base64,[^"]+" alt=""></span></div>',
        ),
      ),
    );
    expect(letterheadOf(html), isNot(contains('<img')));
    expect(html, isNot(contains('{{')));
  });

  test('sem logo a faixa não traz selo nem token sobrando', () async {
    final html = await renderVisit();

    final band = bandOf(html);
    expect(band, isNot(contains('sf-banner-badge')));
    expect(band, isNot(contains('report_banner_logo')));
    expect(letterheadOf(html), isNot(contains('<img')));
  });

  test('arte do emissor substitui a faixa laranja e mantém o selo', () async {
    ReportHeaderBand.configure(ReportHeaderBand(artPath: art.path));

    final html = await renderVisit(logoPath: logo.path);

    final band = bandOf(html);
    expect(band, startsWith('<div class="sf-banner sf-banner--custom">'));
    expect(band, isNot(contains(await defaultBannerSrc())));
    expect(
      band,
      contains(
        RegExp(r'<img class="sf-banner-img" src="data:image/jpeg;base64,'),
      ),
    );
    expect(band, contains('class="sf-banner-badge"'));
    expect('<div class="sf-banner'.allMatches(html).length, 1);
  });

  test('arte própria com selo desligado: logo volta ao timbre', () async {
    ReportHeaderBand.configure(
      ReportHeaderBand(artPath: art.path, logoOnBand: false),
    );

    final html = await renderVisit(logoPath: logo.path);

    expect(bandOf(html), isNot(contains('sf-banner-badge')));
    expect(letterheadOf(html), contains('class="sf-issuer-logo"'));
  });

  test(
    'plano gratuito: faixa laranja padrão e nenhum logo do emissor',
    () async {
      ReportBrandingAccess.configure(allowed: false);
      ReportHeaderBand.configure(ReportHeaderBand(artPath: art.path));

      final html = await renderVisit(logoPath: logo.path);

      final band = bandOf(html);
      expect(band, startsWith('<div class="sf-banner">'));
      expect(band, contains(await defaultBannerSrc()));
      expect(band, isNot(contains('sf-banner-badge')));
      expect(letterheadOf(html), isNot(contains('sf-issuer-logo')));
      expect(html, contains('class="sf-footer-brand-logo"'));
    },
  );

  test('arquivo da arte sumiu: volta para a faixa padrão', () async {
    ReportHeaderBand.configure(
      ReportHeaderBand(artPath: '${dir.path}/apagada.jpg'),
    );

    final html = await renderVisit();

    final band = bandOf(html);
    expect(band, startsWith('<div class="sf-banner">'));
    expect(band, contains(await defaultBannerSrc()));
  });

  test(
    'CSS só posiciona o selo (medidas vêm do estilo inline) e preserva cor '
    'na impressão',
    () async {
      final css = await rootBundle.loadString(
        RelatorioHtmlRenderer.baseCssAsset,
      );
      final banner = RegExp(
        r'\.sf-banner\s*\{[^}]*\}',
      ).firstMatch(css)!.group(0)!;
      expect(banner, contains('position: relative'));
      final badge = RegExp(
        r'\.sf-banner-badge\s*\{[^}]*\}',
      ).firstMatch(css)!.group(0)!;
      expect(badge, contains('position: absolute'));
      // Tamanho e posição são por usuário (logoScale): vêm do estilo inline,
      // não da CSS estática.
      expect(badge, isNot(contains('height:')));
      expect(badge, isNot(contains('background: #FFFFFF')));
      expect(badge, contains('print-color-adjust: exact'));
    },
  );

  test('estilo inline do selo reflete o tamanho escolhido do logo', () async {
    ReportHeaderBand.configure(
      const ReportHeaderBand(logoScale: 1.5),
    );

    final html = await renderVisit(logoPath: logo.path);

    final band = bandOf(html);
    final geometry = ReportHeaderBand.logoGeometry(1.5);
    expect(
      band,
      contains('height:${(geometry.heightFrac * 100).toStringAsFixed(2)}%'),
    );
    expect(
      band,
      contains(
        'max-width:${(geometry.maxWidthFrac * 100).toStringAsFixed(2)}%',
      ),
    );
  });
}
