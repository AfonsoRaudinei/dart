import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/html_templates/report_header_band.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/settings/data/report_banner_crop.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/domain/settings_models.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/modules/settings/presentation/screens/report_branding_screen.dart';

import '../../support/path_provider_test_bindings.dart';

/// Imagem com faixas horizontais: vermelho em cima, verde no meio, azul
/// embaixo — o corte mostra de onde a faixa saiu.
Uint8List _stripedJpg({required int width, required int height}) {
  final image = img.Image(width: width, height: height);
  final third = height ~/ 3;
  img.fillRect(
    image,
    x1: 0,
    y1: 0,
    x2: width - 1,
    y2: third - 1,
    color: img.ColorRgb8(220, 20, 20),
  );
  img.fillRect(
    image,
    x1: 0,
    y1: third,
    x2: width - 1,
    y2: 2 * third - 1,
    color: img.ColorRgb8(20, 200, 20),
  );
  img.fillRect(
    image,
    x1: 0,
    y1: 2 * third,
    x2: width - 1,
    y2: height - 1,
    color: img.ColorRgb8(20, 20, 220),
  );
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

img.Color _center(Uint8List jpeg) {
  final decoded = img.decodeImage(jpeg)!;
  return decoded.getPixel(decoded.width ~/ 2, decoded.height ~/ 2);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installPathProviderTestBindings();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('report_banner_');
  });

  tearDown(() async {
    LocalSessionIdentity.resetForTesting();
    ReportHeaderBand.configure(const ReportHeaderBand());
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  group('cropReportBanner', () {
    test('foto alta: corta na proporção da faixa e reduz para 2400 px', () {
      final crop = cropReportBanner(
        ReportBannerCropRequest(_stripedJpg(width: 3000, height: 2000)),
      )!;
      expect(crop.width, ReportHeaderBand.recommendedWidth);
      expect(crop.height, (2400 / ReportHeaderBand.aspectRatio).round());
      expect(crop.sourceCropWidth, 3000);
      // Corte no centro: faixa verde.
      final c = _center(crop.jpeg);
      expect(c.g, greaterThan(150));
      expect(c.r, lessThan(80));
    });

    test('focusY escolhe a altura do corte (0 topo, 1 base)', () {
      final bytes = _stripedJpg(width: 1600, height: 1200);
      final top = cropReportBanner(ReportBannerCropRequest(bytes, focusY: 0))!;
      final bottom = cropReportBanner(
        ReportBannerCropRequest(bytes, focusY: 1),
      )!;
      expect(_center(top.jpeg).r, greaterThan(150));
      expect(_center(bottom.jpeg).b, greaterThan(150));
    });

    test('arte mais larga que a faixa: corte centrado na horizontal', () {
      final crop = cropReportBanner(
        ReportBannerCropRequest(_stripedJpg(width: 3000, height: 300)),
      )!;
      expect(
        crop.width / crop.height,
        closeTo(ReportHeaderBand.aspectRatio, 0.02),
      );
      expect(
        crop.sourceCropWidth,
        (300 * ReportHeaderBand.aspectRatio).round(),
      );
    });

    test('não amplia arte pequena', () {
      final crop = cropReportBanner(
        ReportBannerCropRequest(_stripedJpg(width: 800, height: 600)),
      )!;
      expect(crop.width, 800);
      expect(crop.sourceCropWidth, lessThan(ReportHeaderBand.minSharpWidth));
    });

    test('bytes que não são imagem devolvem null', () {
      expect(
        cropReportBanner(ReportBannerCropRequest(Uint8List.fromList([1, 2]))),
        isNull,
      );
    });
  });

  group('SettingsRepository — faixa', () {
    test(
      'cria a faixa a partir do original e avisa quando é pequena',
      () async {
        final repo = SettingsRepository(await SharedPreferences.getInstance());
        final big = File('${tempDir.path}/campanha.jpg');
        await big.writeAsBytes(_stripedJpg(width: 2600, height: 1000));
        final small = File('${tempDir.path}/pequena.jpg');
        await small.writeAsBytes(_stripedJpg(width: 700, height: 400));

        final ok = await repo.createReportBannerFromSource(big.path);
        expect(ok.error, isNull);
        expect(ok.warning, isNull);
        expect(ok.sourcePath, big.path);
        final saved = img.decodeImage(await File(ok.path!).readAsBytes())!;
        expect(
          saved.width / saved.height,
          closeTo(ReportHeaderBand.aspectRatio, 0.02),
        );

        final warn = await repo.createReportBannerFromSource(small.path);
        expect(warn.path, isNotNull);
        expect(warn.warning, contains('2400 × 314 px'));

        final missing = await repo.createReportBannerFromSource(
          '${tempDir.path}/nao_existe.jpg',
        );
        expect(missing.path, isNull);
        expect(missing.error, isNotNull);

        await File(ok.path!).delete();
        await File(warn.path!).delete();
      },
    );

    test('grava e relê arte, original, corte e selo do logo', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = SettingsRepository(prefs);
      final art = File('${tempDir.path}/faixa.jpg');
      await art.writeAsBytes(_stripedJpg(width: 2400, height: 314));

      final saved = await repo.saveReportBranding(
        ReportBrandingState(
          bannerPath: art.path,
          bannerSourcePath: '${tempDir.path}/original.jpg',
          bannerFocusY: 0.2,
          logoOnBanner: false,
        ),
      );
      expect(saved.bannerPath, art.path);
      expect(saved.bannerSourcePath, '${tempDir.path}/original.jpg');
      expect(saved.bannerFocusY, 0.2);
      expect(saved.logoOnBanner, isFalse);
      expect(saved.isCustomized, isTrue);

      final cleared = await repo.saveReportBranding(
        saved.copyWith(clearBanner: true, logoOnBanner: true),
      );
      expect(cleared.bannerPath, isNull);
      expect(cleared.bannerSourcePath, isNull);
      expect(cleared.bannerFocusY, 0.5);
      expect(cleared.logoOnBanner, isTrue);
      expect(
        prefs.getKeys().where((k) => k.startsWith('report_banner_path')),
        isEmpty,
      );
    });

    test('remover o logo mantém a faixa', () {
      const branding = ReportBrandingState(
        logoPath: '/logo.png',
        bannerPath: '/faixa.jpg',
        bannerSourcePath: '/original.jpg',
        bannerFocusY: 0.3,
        logoOnBanner: false,
      );
      final next = branding.copyWith(clearLogo: true);
      expect(next.hasCustomLogo, isFalse);
      expect(next.bannerPath, '/faixa.jpg');
      expect(next.bannerSourcePath, '/original.jpg');
      expect(next.bannerFocusY, 0.3);
      expect(next.logoOnBanner, isFalse);
    });

    test('faixa de outra conta não aparece para o usuário ativo', () async {
      SharedPreferences.setMockInitialValues({
        'report_logo_user_id': 'user-antigo',
        'report_banner_path': '/faixa_antiga.jpg',
      });
      LocalSessionIdentity.remember('user-novo');
      final repo = SettingsRepository(await SharedPreferences.getInstance());

      final loaded = repo.loadReportBranding();
      expect(loaded.bannerPath, isNull);
      expect(loaded.logoOnBanner, isTrue);
    });

    test(
      'pasta do app mudou (atualização no iOS): reencontra faixa e original',
      () async {
        final stamp = DateTime.now().microsecondsSinceEpoch;
        final docs = Directory.systemTemp.path;
        final banner = File('$docs/report_banner_$stamp.jpg');
        final source = File('$docs/report_banner_src_$stamp.jpg');
        banner.writeAsBytesSync(_stripedJpg(width: 2400, height: 314));
        source.writeAsBytesSync(_stripedJpg(width: 900, height: 900));
        addTearDown(() {
          if (banner.existsSync()) banner.deleteSync();
          if (source.existsSync()) source.deleteSync();
        });
        const oldDir = '/var/mobile/Containers/Data/Application/OLD/Documents';
        SharedPreferences.setMockInitialValues({
          'report_banner_path': '$oldDir/report_banner_$stamp.jpg',
          'report_banner_source_path': '$oldDir/report_banner_src_$stamp.jpg',
          'report_banner_focus_y': 0.2,
        });
        final repo = SettingsRepository(await SharedPreferences.getInstance());

        final relocated = await repo.relocateReportBannerFiles();
        expect(relocated.bannerPath, banner.path);
        expect(relocated.bannerSourcePath, source.path);
        expect(relocated.bannerFocusY, 0.2);
        expect(repo.loadReportBranding().bannerPath, banner.path);
      },
    );

    test('faixa sumida de vez fica como está (a nuvem restaura)', () async {
      SharedPreferences.setMockInitialValues({
        'report_banner_path': '/OLD/Documents/report_banner_nao_existe.jpg',
      });
      final repo = SettingsRepository(await SharedPreferences.getInstance());

      final relocated = await repo.relocateReportBannerFiles();
      expect(
        relocated.bannerPath,
        '/OLD/Documents/report_banner_nao_existe.jpg',
      );
    });

    test('caminho no bucket é fixo e fica na pasta do usuário', () {
      expect(
        SettingsRepository.reportBannerStoragePath('abc'),
        'abc/report_banner.jpg',
      );
    });
  });

  group('ReportBrandingNotifier', () {
    test('publica faixa e selo para os renderers', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = SettingsRepository(prefs);
      final art = File('${tempDir.path}/faixa.jpg');
      await art.writeAsBytes(_stripedJpg(width: 2400, height: 314));
      await repo.saveReportBranding(ReportBrandingState(bannerPath: art.path));

      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container.read(reportBrandingProvider);
      expect(ReportHeaderBand.current.artPath, art.path);
      expect(ReportHeaderBand.current.logoOnBand, isTrue);

      await container
          .read(reportBrandingProvider.notifier)
          .setLogoOnBanner(false);
      expect(ReportHeaderBand.current.logoOnBand, isFalse);

      await container.read(reportBrandingProvider.notifier).clearBanner();
      expect(ReportHeaderBand.current.hasCustomArt, isFalse);
      expect(container.read(reportBrandingProvider).hasCustomBanner, isFalse);
      // A faixa trocada não fica esquecida em Documents.
      expect(await art.exists(), isFalse);
      expect(prefs.getString('report_banner_sync_status'), 'pending_sync');
    });

    test('ajustar o corte refaz a faixa a partir do original', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = SettingsRepository(prefs);
      final source = File('${tempDir.path}/original.jpg');
      await source.writeAsBytes(_stripedJpg(width: 1600, height: 1200));
      final first = await repo.createReportBannerFromSource(source.path);
      await repo.saveReportBranding(
        ReportBrandingState(
          bannerPath: first.path,
          bannerSourcePath: source.path,
        ),
      );

      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.read(reportBrandingProvider);

      final result = await container
          .read(reportBrandingProvider.notifier)
          .adjustBannerFocus(0);
      final state = container.read(reportBrandingProvider);
      expect(result.error, isNull);
      expect(state.bannerFocusY, 0);
      expect(state.bannerPath, isNot(first.path));
      expect(state.bannerSourcePath, source.path);
      expect(await File(first.path!).exists(), isFalse);
      expect(await source.exists(), isTrue);
      expect(
        _center(await File(state.bannerPath!).readAsBytes()).r,
        greaterThan(150),
      );
      expect(ReportHeaderBand.current.artPath, state.bannerPath);
      await File(state.bannerPath!).delete();
    });
  });

  group('ReportBannerPreview', () {
    testWidgets('sem arte mostra a faixa padrão e o selo do logo', (
      tester,
    ) async {
      final logo = File('${tempDir.path}/logo.png');
      final logoImage = img.Image(width: 200, height: 100);
      logo.writeAsBytesSync(img.encodePng(logoImage));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: ReportBannerPreview(
                bannerPath: null,
                logoSource: logo.path,
              ),
            ),
          ),
        ),
      );

      final art = tester.widget<Image>(
        find.byKey(const ValueKey('report-banner-art')),
      );
      expect(art.image, isA<AssetImage>());
      expect(
        find.byKey(const ValueKey('report-banner-logo-badge')),
        findsOneWidget,
      );
      final size = tester.getSize(find.byType(ReportBannerPreview));
      expect(
        size.width / size.height,
        closeTo(ReportHeaderBand.aspectRatio, 0.05),
      );
    });

    testWidgets('selo desligado: sem logo sobre a arte própria', (
      tester,
    ) async {
      final art = File('${tempDir.path}/faixa.jpg');
      art.writeAsBytesSync(_stripedJpg(width: 2400, height: 314));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportBannerPreview(bannerPath: art.path, logoSource: null),
          ),
        ),
      );

      final image = tester.widget<Image>(
        find.byKey(const ValueKey('report-banner-art')),
      );
      expect(image.image, isA<FileImage>());
      expect(
        find.byKey(const ValueKey('report-banner-logo-badge')),
        findsNothing,
      );
    });
  });
}
