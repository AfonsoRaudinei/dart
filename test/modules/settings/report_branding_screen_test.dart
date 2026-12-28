import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/domain/settings_models.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/modules/settings/presentation/screens/report_branding_screen.dart';

class _FakeRemote implements ReportBrandingRemote {
  @override
  String? userId = 'user-a';

  String? name;
  String? logoUrl;
  Completer<void>? fetchGate;
  final updates = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>?> fetch(String userId) async {
    await fetchGate?.future;
    return {'report_brand_name': name, 'report_logo_url': logoUrl};
  }

  @override
  Future<void> update(String userId, Map<String, dynamic> values) async {
    updates.add(values);
    name = values['report_brand_name'] as String?;
    logoUrl = values['report_logo_url'] as String?;
  }

  @override
  Future<String> uploadLogo(String localPath, String userId) async =>
      'https://cdn.example.com/${localPath.split('/').last}';
}

class _DocumentsAt extends PathProviderPlatform {
  _DocumentsAt(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _SpyRepository extends SettingsRepository {
  _SpyRepository(super.prefs, {required super.remote});

  int saves = 0;
  bool failSave = false;
  String? pickedPath;

  @override
  Future<ReportBrandingState> saveReportBranding(ReportBrandingState branding) {
    if (failSave) throw StateError('disco cheio');
    saves++;
    return super.saveReportBranding(branding);
  }

  @override
  Future<ReportLogoPickResult> pickAndSaveReportLogo(
    ImageSource source,
  ) async => ReportLogoPickResult(path: pickedPath);
}

void main() {
  const savedUrl = 'https://cdn.example.com/salvo.png';
  late Directory dir;
  late File savedLogo;
  late File newLogo;
  late SharedPreferences prefs;
  late _FakeRemote remote;
  late _SpyRepository repo;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('branding_screen_');
    final png = img.encodePng(img.Image(width: 8, height: 8));
    savedLogo = File('${dir.path}/salvo.png')..writeAsBytesSync(png);
    newLogo = File('${dir.path}/novo.png')..writeAsBytesSync(png);
    SharedPreferences.setMockInitialValues({
      'report_brand_name': 'Antigo',
      'report_logo_path': savedLogo.path,
      'report_logo_remote_url': savedUrl,
      'report_logo_sync_status': 'synced',
      'report_logo_user_id': 'user-a',
    });
    LocalSessionIdentity.remember('user-a');
    prefs = await SharedPreferences.getInstance();
    remote = _FakeRemote()
      ..name = 'Antigo'
      ..logoUrl = savedUrl;
    repo = _SpyRepository(prefs, remote: remote);
  });

  tearDown(() {
    LocalSessionIdentity.resetForTesting();
    dir.deleteSync(recursive: true);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: ReportBrandingScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool saveEnabled(WidgetTester tester) => tester
      .widget<FilledButton>(find.widgetWithText(FilledButton, 'Salvar'))
      .enabled;

  String fieldText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  Future<void> tapAndSettle(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  const unsaved = 'Você tem alterações não salvas.';

  testWidgets('depois de atualizar o app a tela acha o logo salvo', (
    tester,
  ) async {
    final originalPlatform = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _DocumentsAt(dir.path);
    addTearDown(() => PathProviderPlatform.instance = originalPlatform);
    await prefs.setString(
      'report_logo_path',
      '${dir.path}/container-antigo/salvo.png',
    );
    repo = _SpyRepository(prefs, remote: remote);

    await pumpScreen(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReportBrandingScreen)),
    );
    expect(container.read(reportBrandingProvider).logoPath, savedLogo.path);
    expect(saveEnabled(tester), isFalse);
  });

  testWidgets('digitar não grava; Salvar grava uma vez e confirma', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(saveEnabled(tester), isFalse);
    expect(find.text(unsaved), findsNothing);

    await tester.enterText(find.byType(TextField), 'Agro Forte');
    await tester.pumpAndSettle();
    expect(saveEnabled(tester), isTrue);
    expect(find.text(unsaved), findsOneWidget);
    expect(repo.saves, 0);
    expect(remote.updates, isEmpty);
    expect(prefs.getString('report_brand_name'), 'Antigo');

    await tester.enterText(find.byType(TextField), 'Antigo');
    await tester.pumpAndSettle();
    expect(saveEnabled(tester), isFalse);

    await tester.enterText(find.byType(TextField), 'Agro Forte');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Salvar');

    expect(repo.saves, 1);
    expect(remote.updates, hasLength(1));
    expect(prefs.getString('report_brand_name'), 'Agro Forte');
    expect(prefs.getString('report_logo_path'), savedLogo.path);
    expect(
      find.text('Salvo. Já vale para o login e os próximos relatórios.'),
      findsOneWidget,
    );
    expect(saveEnabled(tester), isFalse);
    expect(find.text(unsaved), findsNothing);
  });

  testWidgets('galeria, remover e padrão só mexem no rascunho', (tester) async {
    repo.pickedPath = newLogo.path;
    await pumpScreen(tester);

    await tapAndSettle(tester, 'Galeria');
    expect(saveEnabled(tester), isTrue);
    await tapAndSettle(tester, 'Remover logo');
    expect(find.text('Remover logo'), findsNothing);
    await tapAndSettle(tester, 'Câmera');
    await tapAndSettle(tester, 'Padrão SoloForte');

    expect(fieldText(tester), isEmpty);
    expect(repo.saves, 0);
    expect(remote.updates, isEmpty);
    expect(prefs.getString('report_brand_name'), 'Antigo');
    expect(prefs.getString('report_logo_path'), savedLogo.path);
    expect(prefs.getString('report_logo_remote_url'), savedUrl);

    await tapAndSettle(tester, 'Salvar');

    expect(repo.saves, 1);
    expect(prefs.getString('report_brand_name'), isNull);
    expect(prefs.getString('report_logo_path'), isNull);
    expect(prefs.getString('report_logo_remote_url'), isNull);
    expect(remote.name, isNull);
    expect(remote.logoUrl, isNull);
  });

  testWidgets('logo escolhido é gravado ao salvar', (tester) async {
    repo.pickedPath = newLogo.path;
    await pumpScreen(tester);

    await tapAndSettle(tester, 'Galeria');
    await tapAndSettle(tester, 'Salvar');

    expect(repo.saves, 1);
    expect(prefs.getString('report_logo_path'), newLogo.path);
    expect(remote.logoUrl, 'https://cdn.example.com/novo.png');
  });

  testWidgets('refresh que termina depois não apaga a edição', (tester) async {
    remote
      ..name = 'Da nuvem'
      ..fetchGate = Completer<void>();
    repo.pickedPath = newLogo.path;
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'Digitando');
    await tapAndSettle(tester, 'Galeria');
    remote.fetchGate!.complete();
    await tester.pumpAndSettle();

    expect(fieldText(tester), 'Digitando');
    expect(saveEnabled(tester), isTrue);
    await tapAndSettle(tester, 'Salvar');
    expect(prefs.getString('report_brand_name'), 'Digitando');
    expect(prefs.getString('report_logo_path'), newLogo.path);
  });

  testWidgets('sem edição, o campo acompanha o que veio da nuvem', (
    tester,
  ) async {
    remote.name = 'Da nuvem';
    await pumpScreen(tester);

    expect(fieldText(tester), 'Da nuvem');
    expect(saveEnabled(tester), isFalse);
  });

  testWidgets('falha ao salvar mantém o rascunho e diz o próximo passo', (
    tester,
  ) async {
    repo.failSave = true;
    await pumpScreen(tester);

    await tester.enterText(find.byType(TextField), 'Agro Forte');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Salvar');

    expect(find.text('Não deu para salvar. Tente novamente.'), findsOneWidget);
    expect(fieldText(tester), 'Agro Forte');
    expect(saveEnabled(tester), isTrue);
  });
}
