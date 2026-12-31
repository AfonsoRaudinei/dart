import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/settings/data/report_logo_relocate.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/domain/settings_models.dart';

import '../../support/path_provider_test_bindings.dart';

Uint8List _pngBytes({required int size}) {
  final image = img.Image(width: size, height: size);
  img.fill(image, color: img.ColorRgb8(20, 40, 160));
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installPathProviderTestBindings();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('report_logo_');
  });

  tearDown(() async {
    LocalSessionIdentity.resetForTesting();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('rejeita formato que não é png/jpg', () async {
    final file = File('${tempDir.path}/logo.webp');
    await file.writeAsBytes(_pngBytes(size: 128));

    final result = await SettingsRepository.validateReportLogoFile(file.path);
    expect(result.error, 'Use um logo em PNG ou JPG.');
  });

  test('aceita png e avisa quando o lado é menor que 128 px', () async {
    final file = File('${tempDir.path}/logo.png');
    await file.writeAsBytes(_pngBytes(size: 64));

    final result = await SettingsRepository.validateReportLogoFile(file.path);
    expect(result.error, isNull);
    expect(result.warning, contains('128 px'));
  });

  test('save local-first não troca o path do arquivo pela URL', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepository(prefs);
    final local = File('${tempDir.path}/meu_logo.png');
    await local.writeAsBytes(_pngBytes(size: 128));

    final saved = await repo.saveReportBranding(
      ReportBrandingState(
        logoPath: local.path,
        localPath: local.path,
        uploadedAt: DateTime.utc(2026, 12, 26),
        remoteUrl: 'https://example.com/logo.png',
        syncStatus: 'pending_sync',
        userId: 'user-1',
      ),
    );

    expect(saved.logoPath, local.path);
    expect(saved.localPath, local.path);
    expect(saved.logoPath, isNot(startsWith('http')));
    expect(prefs.getString('report_logo_path'), local.path);
    expect(
      prefs.getString('report_logo_remote_url'),
      'https://example.com/logo.png',
    );
  });

  test('restore baixa a URL remota quando não há arquivo local', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'report_logo_remote_url',
      'https://cdn.example.com/logo.png',
    );
    await prefs.setString('report_logo_user_id', 'user-restore');
    final bytes = _pngBytes(size: 128);
    final repo = SettingsRepository(prefs, downloadBytes: (_) async => bytes);

    final restored = await repo.restoreLocalLogoIfNeeded();
    expect(restored.logoPath, isNotNull);
    expect(restored.logoPath, isNot(startsWith('http')));
    expect(File(restored.logoPath!).existsSync(), isTrue);
    expect(restored.remoteUrl, 'https://cdn.example.com/logo.png');
    expect(restored.syncStatus, 'synced');
  });

  test('logo da conta anterior não aparece para outro usuário', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepository(prefs);
    final local = File('${tempDir.path}/logo_a.png');
    await local.writeAsBytes(_pngBytes(size: 128));

    await repo.saveReportBranding(
      ReportBrandingState(
        brandName: 'Consultoria A',
        logoPath: local.path,
        localPath: local.path,
        remoteUrl: 'https://cdn.example.com/a.png',
        userId: 'user-a',
        syncStatus: 'synced',
      ),
    );

    LocalSessionIdentity.remember('user-b');
    final loaded = repo.loadReportBranding();
    expect(loaded.logoPath, isNull);
    expect(loaded.brandName, isNull);
    expect(loaded.remoteUrl, isNull);
    expect(loaded.userId, isNull);
  });

  test('save depois da troca de conta carimba o usuário ativo', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepository(prefs);
    final logoA = File('${tempDir.path}/logo_a.png');
    final logoB = File('${tempDir.path}/logo_b.png');
    await logoA.writeAsBytes(_pngBytes(size: 128));
    await logoB.writeAsBytes(_pngBytes(size: 128));

    await repo.saveReportBranding(
      ReportBrandingState(
        brandName: 'Consultoria A',
        logoPath: logoA.path,
        localPath: logoA.path,
        userId: 'user-a',
        syncStatus: 'synced',
      ),
    );

    LocalSessionIdentity.remember('user-b');
    final hidden = repo.loadReportBranding();
    final saved = await repo.saveReportBranding(
      hidden.copyWith(
        logoPath: logoB.path,
        localPath: logoB.path,
        uploadedAt: DateTime.utc(2026, 12, 26),
        syncStatus: 'pending_sync',
        userId: 'user-a',
      ),
    );

    expect(prefs.getString('report_logo_user_id'), 'user-b');
    expect(saved.userId, 'user-b');
    expect(saved.logoPath, logoB.path);
    expect(repo.loadReportBranding().logoPath, logoB.path);
  });

  test(
    'prefs legadas sem user_id não passam o logo para a conta ativa',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final local = File('${tempDir.path}/logo_legado.png');
      await local.writeAsBytes(_pngBytes(size: 128));
      await prefs.setString('report_logo_path', local.path);
      await prefs.setString(
        'report_logo_remote_url',
        'https://cdn.example.com/legado.png',
      );
      await prefs.setString('report_brand_name', 'Consultoria antiga');

      LocalSessionIdentity.remember('user-b');
      final repo = SettingsRepository(prefs);
      final loaded = repo.loadReportBranding();
      expect(loaded.logoPath, isNull);
      expect(loaded.brandName, isNull);
      expect(loaded.remoteUrl, isNull);

      final restored = await repo.restoreLocalLogoIfNeeded();
      expect(restored.logoPath, isNull);
      expect(prefs.getString('report_logo_path'), local.path);
    },
  );

  test(
    'pasta do app mudou (atualização no iOS): reencontra o logo pelo nome',
    () async {
      // getApplicationDocumentsDirectory() é mockado para Directory.systemTemp
      // (installPathProviderTestBindings) — o arquivo precisa estar lá, não
      // em tempDir (subpasta própria deste teste).
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final docs = Directory.systemTemp.path;
      final logo = File('$docs/report_logo_$stamp.png');
      await logo.writeAsBytes(_pngBytes(size: 128));
      addTearDown(() {
        if (logo.existsSync()) logo.deleteSync();
      });
      const oldDir = '/var/mobile/Containers/Data/Application/OLD/Documents';
      SharedPreferences.setMockInitialValues({
        'report_logo_path': '$oldDir/report_logo_$stamp.png',
      });
      final repo = SettingsRepository(await SharedPreferences.getInstance());

      final relocated = await relocateReportLogoFiles(repo);
      expect(relocated.logoPath, logo.path);
      expect(relocated.localPath, logo.path);
      expect(repo.loadReportBranding().logoPath, logo.path);
    },
  );

  test('logo sumido de vez fica como está (a nuvem restaura)', () async {
    SharedPreferences.setMockInitialValues({
      'report_logo_path': '/OLD/Documents/report_logo_nao_existe.png',
    });
    final repo = SettingsRepository(await SharedPreferences.getInstance());

    final relocated = await relocateReportLogoFiles(repo);
    expect(relocated.logoPath, '/OLD/Documents/report_logo_nao_existe.png');
  });
}
