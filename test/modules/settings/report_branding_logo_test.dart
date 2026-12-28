import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/domain/settings_models.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';

import '../../support/path_provider_test_bindings.dart';

Uint8List _pngBytes({required int size}) {
  final image = img.Image(width: size, height: size);
  img.fill(image, color: img.ColorRgb8(20, 40, 160));
  return Uint8List.fromList(img.encodePng(image));
}

class _DocumentsAt extends PathProviderPlatform {
  _DocumentsAt(this.path);

  String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _FakeRemote implements ReportBrandingRemote {
  @override
  String? userId = 'user-a';

  bool offline = false;
  String? name;
  String? logoUrl;
  final updates = <Map<String, dynamic>>[];

  Completer<void>? fetchGate;
  Completer<void>? updateGate;
  final updateStarted = Completer<void>();

  @override
  Future<Map<String, dynamic>?> fetch(String userId) async {
    if (offline) throw const SocketException('sem rede');
    final row = {'report_brand_name': name, 'report_logo_url': logoUrl};
    await fetchGate?.future;
    return row;
  }

  @override
  Future<void> update(String userId, Map<String, dynamic> values) async {
    if (offline) throw const SocketException('sem rede');
    final gate = updateGate;
    updateGate = null;
    if (gate != null) {
      updateStarted.complete();
      await gate.future;
    }
    updates.add(values);
    name = values['report_brand_name'] as String?;
    if (values.containsKey('report_logo_url')) {
      logoUrl = values['report_logo_url'] as String?;
    }
  }

  @override
  Future<String> uploadLogo(String localPath, String userId) async {
    if (offline) throw const SocketException('sem rede');
    return 'https://cdn.example.com/${localPath.split('/').last}';
  }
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

  group('atualização do app troca a pasta de documentos', () {
    late PathProviderPlatform originalPlatform;
    late _DocumentsAt documents;
    late SharedPreferences prefs;
    late _FakeRemote remote;
    late String oldPath;
    late String newPath;

    SettingsRepository openApp() => SettingsRepository(
      prefs,
      remote: remote,
      downloadBytes: (_) async => null,
    );

    setUp(() async {
      originalPlatform = PathProviderPlatform.instance;
      final before = await Directory('${tempDir.path}/antes').create();
      documents = _DocumentsAt(before.path);
      PathProviderPlatform.instance = documents;

      LocalSessionIdentity.remember('user-a');
      prefs = await SharedPreferences.getInstance();
      remote = _FakeRemote()..offline = true;

      oldPath = '${before.path}/report_logo_1.png';
      await File(oldPath).writeAsBytes(_pngBytes(size: 128));
      final repo = openApp();
      await repo.saveReportBranding(
        ReportBrandingState(
          brandName: 'Agro',
          logoPath: oldPath,
          localPath: oldPath,
          syncStatus: 'pending_sync',
        ),
      );
      await repo.syncReportBrandingRemote();

      final after = await before.rename('${tempDir.path}/depois');
      documents.path = after.path;
      newPath = '${after.path}/report_logo_1.png';
    });

    tearDown(() => PathProviderPlatform.instance = originalPlatform);

    test('sem internet o logo salvo continua aparecendo', () async {
      final repo = openApp();

      final restored = await repo.restoreLocalLogoIfNeeded();

      expect(restored.logoPath, newPath);
      expect(restored.localPath, newPath);
      expect(restored.syncStatus, 'pending_sync');
      expect(repo.loadReportBranding().logoPath, newPath);
    });

    test('notifier entrega o caminho da pasta atual', () async {
      final notifier = ReportBrandingNotifier(openApp());
      addTearDown(notifier.dispose);
      late ReportBrandingState seen;
      notifier.addListener((state) => seen = state);
      await pumpEventQueue();

      expect(seen.logoPath, newPath);
      expect(seen.syncStatus, 'pending_sync');
    });

    test('logo pendente é enviado mesmo sem ler a marca antes', () async {
      remote.offline = false;

      final synced = await openApp().syncReportBrandingRemote();

      expect(remote.logoUrl, 'https://cdn.example.com/report_logo_1.png');
      expect(synced.syncStatus, 'synced');
      expect(synced.logoPath, newPath);
      expect(prefs.getString('report_logo_path'), newPath);
    });

    test('outra conta continua sem ver o logo', () async {
      LocalSessionIdentity.remember('user-b');

      final restored = await openApp().restoreLocalLogoIfNeeded();

      expect(restored.logoPath, isNull);
      expect(prefs.getString('report_logo_path'), oldPath);
    });

    test('arquivo que não existe mais mantém a pref', () async {
      await File(newPath).delete();

      final restored = await openApp().restoreLocalLogoIfNeeded();

      expect(restored.logoPath, oldPath);
      expect(prefs.getString('report_logo_path'), oldPath);
    });
  });

  group('marca salva não se perde', () {
    const oldUrl = 'https://cdn.example.com/antigo.png';
    late SharedPreferences prefs;
    late _FakeRemote remote;
    late SettingsRepository repo;

    setUp(() async {
      LocalSessionIdentity.remember('user-a');
      prefs = await SharedPreferences.getInstance();
      remote = _FakeRemote();
      repo = SettingsRepository(
        prefs,
        remote: remote,
        downloadBytes: (_) async => _pngBytes(size: 128),
      );
    });

    Future<File> logoFile(String name) async {
      final file = File('${tempDir.path}/$name');
      await file.writeAsBytes(_pngBytes(size: 128));
      return file;
    }

    Future<void> save({
      String? name,
      File? logo,
      String? remoteUrl,
      String syncStatus = 'pending_sync',
    }) {
      return repo.saveReportBranding(
        ReportBrandingState(
          brandName: name,
          logoPath: logo?.path,
          localPath: logo?.path,
          remoteUrl: remoteUrl,
          syncStatus: syncStatus,
        ),
      );
    }

    test('pendente vence a nuvem no refresh e é reenviado depois', () async {
      remote
        ..name = 'Antigo'
        ..offline = true;
      await save(name: 'Novo');
      await repo.syncReportBrandingRemote();
      expect(repo.loadReportBranding().syncStatus, 'pending_sync');

      remote.offline = false;
      final refreshed = await repo.loadRemoteReportBranding();
      expect(refreshed!.brandName, 'Novo');

      final synced = await repo.syncReportBrandingRemote();
      expect(remote.name, 'Novo');
      expect(synced.syncStatus, 'synced');
    });

    test('notifier reenvia a pendência ao atualizar', () async {
      remote.name = 'Antigo';
      await save(name: 'Novo');

      final notifier = ReportBrandingNotifier(repo);
      addTearDown(notifier.dispose);
      late ReportBrandingState seen;
      notifier.addListener((state) => seen = state);
      await pumpEventQueue();

      expect(remote.name, 'Novo');
      expect(seen.brandName, 'Novo');
      expect(seen.syncStatus, 'synced');
    });

    test('logo removido sem internet não volta', () async {
      remote
        ..logoUrl = oldUrl
        ..offline = true;
      await save(name: 'Agro');
      await repo.syncReportBrandingRemote();

      remote.offline = false;
      await repo.restoreLocalLogoIfNeeded();
      await repo.loadRemoteReportBranding();
      expect(repo.loadReportBranding().logoPath, isNull);
      expect(repo.loadReportBranding().remoteUrl, isNull);

      await repo.syncReportBrandingRemote();
      expect(remote.logoUrl, isNull);
      final refreshed = await repo.loadRemoteReportBranding();
      expect(refreshed!.logoPath, isNull);
      expect(refreshed.remoteUrl, isNull);
    });

    test('salvar só o nome sem arquivo local mantém a URL do logo', () async {
      remote.logoUrl = oldUrl;
      await save(name: 'Só o nome', remoteUrl: oldUrl);

      final synced = await repo.syncReportBrandingRemote();

      expect(remote.name, 'Só o nome');
      expect(remote.logoUrl, oldUrl);
      expect(synced.remoteUrl, oldUrl);
      expect(synced.syncStatus, 'synced');
    });

    test(
      'envio antigo que termina depois não vence o salvamento novo',
      () async {
        final gate = Completer<void>();
        remote.updateGate = gate;
        await save(name: 'Primeiro', logo: await logoFile('a.png'));
        final first = repo.syncReportBrandingRemote();
        await remote.updateStarted.future;

        await save(name: 'Segundo');
        final second = repo.syncReportBrandingRemote();
        await pumpEventQueue();
        expect(remote.updates, isEmpty, reason: 'o novo espera o antigo');
        gate.complete();

        final afterFirst = await first;
        expect(afterFirst.brandName, 'Segundo');
        expect(afterFirst.logoPath, isNull);
        await second;

        expect(remote.name, 'Segundo');
        expect(remote.logoUrl, isNull);
        final local = repo.loadReportBranding();
        expect(local.brandName, 'Segundo');
        expect(local.logoPath, isNull);
        expect(local.remoteUrl, isNull);
        expect(local.syncStatus, 'synced');
      },
    );

    test('resposta da nuvem que chega depois de salvar é descartada', () async {
      remote
        ..name = 'Antigo'
        ..fetchGate = Completer<void>();
      await save(name: 'Antigo', syncStatus: 'synced');
      final refresh = repo.loadRemoteReportBranding();

      await save(name: 'Novo');
      await repo.syncReportBrandingRemote();
      remote.fetchGate!.complete();
      await refresh;

      expect(repo.loadReportBranding().brandName, 'Novo');
    });

    test('sem sessão o envio continua pendente', () async {
      remote.userId = null;
      await save(name: 'Agro', remoteUrl: oldUrl);

      final result = await repo.syncReportBrandingRemote();

      expect(remote.updates, isEmpty);
      expect(result.syncStatus, 'pending_sync');
      expect(result.remoteUrl, oldUrl);
    });

    test('pendência de uma conta não sobe para outra', () async {
      await save(name: 'Consultoria A');

      LocalSessionIdentity.remember('user-b');
      remote.userId = 'user-b';
      await repo.syncReportBrandingRemote();

      expect(remote.updates, isEmpty);
    });

    test('restore baixa o logo sem apagar a pendência', () async {
      await save(name: 'Agro', remoteUrl: oldUrl);

      final restored = await repo.restoreLocalLogoIfNeeded();

      expect(restored.logoPath, isNotNull);
      expect(restored.syncStatus, 'pending_sync');
    });
  });
}
