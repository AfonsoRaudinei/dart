import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/services/client_stats_service.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/client.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/clients_providers.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/field_providers.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/screens/client_detail_screen.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _OfflineLinks extends ProducerLinkRepository {
  _OfflineLinks() : super(Supabase.instance.client);

  @override
  Future<List<ProducerLinkedClient>> loadLinkedConsultantData() async =>
      const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const userId = 'consultor-android';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('client_detail_android');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => tempDir.path);
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
  });

  setUp(() {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember(userId);
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    LocalSessionIdentity.resetForTesting();
  });

  testWidgets('no Android todas as ações da ficha ficam com o rótulo inteiro', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final client = Client(
      id: 'cli-1',
      name: 'Fazenda Boa',
      phone: '63999999999',
      city: 'Pium',
      state: 'TO',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final oldOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('A RenderFlex overflowed') &&
          details.toString().contains('client_detail_farm_sections.dart')) {
        return;
      }
      oldOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = oldOnError);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          producerLinkRepositoryProvider.overrideWith((ref) => _OfflineLinks()),
          clientDetailProvider.overrideWith((ref, id) async => client),
          clientCulturasProvider.overrideWith((ref, id) async => []),
          clientDrawingCropRowsProvider.overrideWith((ref, id) async => []),
          clientDrawingFieldsProvider.overrideWith((ref, id) async => []),
          clientStatsProvider.overrideWith(
            (ref, id) async => ClientStats.empty,
          ),
          clientsListProvider.overrideWith((ref) async => [client]),
        ],
        child: const MaterialApp(home: ClientDetailScreen(clientId: 'cli-1')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('client_detail_actions')), findsOneWidget);
    for (final label in [
      'Ligar',
      'WhatsApp',
      'Relatórios',
      'Convite',
      'Agenda',
      'Visita',
      'Perfil',
    ]) {
      final finder = find.text(label);
      expect(finder, findsOneWidget);
      final rect = tester.getRect(finder);
      expect(rect.width, greaterThan(20));
      expect(rect.right, lessThanOrEqualTo(412));
      expect(rect.left, greaterThanOrEqualTo(0));
    }

    debugDefaultTargetPlatformOverride = null;
    FlutterError.onError = oldOnError;
  });
}
