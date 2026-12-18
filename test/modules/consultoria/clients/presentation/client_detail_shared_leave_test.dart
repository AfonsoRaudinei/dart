import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer.dart';
import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer_provider.dart';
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

class _LeaveWriter implements ISharedConsultantCadastroWriter {
  var noticeActive = true;
  var markedLeft = false;

  @override
  Future<String?> materialize(SharedConsultantCadastroPayload payload) async =>
      'local-1';

  @override
  Future<bool> alreadyMaterialized(String sourceClientId) async => true;

  @override
  Future<Set<String>> materializedSourceClientIds() async => {'origem-1'};

  @override
  Future<String?> localClientIdForSource(String sourceClientId) async =>
      sourceClientId == 'origem-1' ? 'local-1' : null;

  @override
  Future<SharedCadastroNotice?> noticeForLocalClient(
    String localClientId,
  ) async {
    if (!noticeActive || localClientId != 'local-1') return null;
    return const SharedCadastroNotice(
      localClientId: 'local-1',
      sharedByName: 'Consultor Dono',
    );
  }

  @override
  Future<void> markLeft(String sourceClientId) async {
    markedLeft = true;
    noticeActive = false;
  }
}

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
  const userId = 'consultor-recebe';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('client_detail_leave');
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

  tearDown(LocalSessionIdentity.resetForTesting);

  testWidgets('ficha compartilhada mostra sair e o aviso some', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final writer = _LeaveWriter();
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final client = Client(
      id: 'local-1',
      name: 'Fazenda Boa',
      phone: '63999999999',
      city: 'Pium',
      state: 'TO',
      createdAt: DateTime.utc(2026, 1, 1),
      sharedByName: 'Consultor Dono',
      sharedCadastroNotice: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          sharedConsultantCadastroWriterProvider.overrideWith((ref) => writer),
          producerLinkRepositoryProvider.overrideWith((ref) => _OfflineLinks()),
          clientDetailProvider.overrideWith((ref, id) async {
            if (!writer.noticeActive) {
              return client.withSharedCadastroNotice(noticeActive: false);
            }
            return client;
          }),
          clientCulturasProvider.overrideWith((ref, id) async => []),
          clientDrawingCropRowsProvider.overrideWith((ref, id) async => []),
          clientDrawingFieldsProvider.overrideWith((ref, id) async => []),
          clientStatsProvider.overrideWith(
            (ref, id) async => ClientStats.empty,
          ),
          clientsListProvider.overrideWith((ref) async => [client]),
        ],
        child: const MaterialApp(home: ClientDetailScreen(clientId: 'local-1')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.text('Dados compartilhados por Consultor Dono.'),
      findsOneWidget,
    );
    expect(find.text('Sair do compartilhamento'), findsOneWidget);

    await tester.tap(find.text('Sair do compartilhamento'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.text('O cadastro continua com você. O aviso some.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Sair do compartilhamento').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(writer.markedLeft, isTrue);
    expect(find.text('Dados compartilhados por Consultor Dono.'), findsNothing);
    expect(find.text('Fazenda Boa'), findsWidgets);
  });
}
