import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/i_marketing_case_repository.dart';
import 'package:soloforte_app/modules/marketing/data/services/marketing_sync_service.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/ui/screens/login_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpLogin(WidgetTester tester) async {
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
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
  }

  testWidgets('iOS mostra o botão oficial Continuar com a Apple', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await pumpLogin(tester);

      expect(find.text('Continuar com a Apple'), findsOneWidget);
      expect(find.byType(SignInWithAppleButton), findsOneWidget);
      expect(find.byKey(const Key('login-apple-sign-in')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Android não mostra o botão da Apple', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pumpLogin(tester);

      expect(find.text('Continuar com a Apple'), findsNothing);
      expect(find.byType(SignInWithAppleButton), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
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
