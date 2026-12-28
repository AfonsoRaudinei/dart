import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/session/apple_role_choice.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/i_marketing_case_repository.dart';
import 'package:soloforte_app/modules/marketing/data/services/marketing_sync_service.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/ui/screens/login_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('com escolha Apple pendente mostra Produtor e Consultor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/public-map',
          builder: (_, _) => const Scaffold(body: Text('mapa publico')),
        ),
        GoRoute(
          path: '/recover-password',
          builder: (_, _) => const SizedBox.shrink(),
        ),
        GoRoute(path: '/register', builder: (_, _) => const SizedBox.shrink()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            SettingsRepository(prefs),
          ),
          marketingCaseRepositoryProvider.overrideWithValue(_NoopRepo()),
          marketingSyncServiceProvider.overrideWith(
            (ref) => MarketingSyncService(
              ref.watch(marketingCaseRepositoryProvider),
            ),
          ),
          marketingCasesProvider.overrideWith((ref) {
            return _EmptyCasesNotifier(
              ref.watch(marketingCaseRepositoryProvider),
              ref.watch(marketingSyncServiceProvider),
            );
          }),
          appleRoleChoicePendingProvider.overrideWith(_PendingTrue.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();

    expect(find.text('Tipo de Usuário'), findsOneWidget);
    expect(
      find.text('Escolha como você vai usar o SoloForte.'),
      findsOneWidget,
    );
    expect(find.text('Produtor'), findsOneWidget);
    expect(find.text('Consultor'), findsOneWidget);
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.text('Entrar'), findsNothing);
  });
}

class _PendingTrue extends AppleRoleChoicePending {
  @override
  bool build() => true;
}

class _EmptyCasesNotifier extends MarketingCasesNotifier {
  _EmptyCasesNotifier(
    IMarketingCaseRepository repository,
    MarketingSyncService syncService,
  ) : super(repository, syncService, null) {
    state = const AsyncData([]);
  }
}

class _NoopRepo implements IMarketingCaseRepository {
  @override
  Future<List<MarketingCase>> fetchMarketingCases() async => const [];

  @override
  Future<List<MarketingCase>> getLocalCases() async => const [];

  @override
  Future<void> saveToCache(List<MarketingCase> cases) async {}

  @override
  Future<void> saveSingleToCache(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> saveCase(MarketingCase marketingCase) async =>
      marketingCase;

  @override
  Future<void> updateCase(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> saveAsDraft(MarketingCase marketingCase) async =>
      marketingCase;

  @override
  Future<MarketingCase> getById(String id) async => throw UnimplementedError();

  @override
  Future<MarketingCase> softDelete(String id) async =>
      throw UnimplementedError();
}
