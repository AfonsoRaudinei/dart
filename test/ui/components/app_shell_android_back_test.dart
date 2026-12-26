import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/session/session_controller.dart';
import 'package:soloforte_app/core/session/session_models.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/ui/components/app_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AuthenticatedSessionController extends SessionController {
  @override
  SessionState build() => SessionAuthenticated(
    User.fromJson(const {
      'id': 'user-android-back-1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-07-20T12:00:00.000Z',
      'email': 'android-back@soloforte.app',
    })!,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
  });

  Finder popScopeFinder() =>
      find.byWidgetPredicate((widget) => widget is PopScope);

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('resolveAndroidShellBackStep', () {
    test('teclado aberto só fecha o teclado', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: true,
          modalOpen: true,
          mapSheetOpen: true,
          sideMenuOpen: true,
          isOnMap: false,
        ),
        AndroidShellBackStep.dismissKeyboard,
      );
    });

    test('modal ou sheet do mapa fecha antes do menu', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: true,
          mapSheetOpen: false,
          sideMenuOpen: true,
          isOnMap: true,
        ),
        AndroidShellBackStep.closeModal,
      );
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: true,
          sideMenuOpen: true,
          isOnMap: true,
        ),
        AndroidShellBackStep.closeModal,
      );
    });

    test('menu aberto fecha antes de voltar ao mapa', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: false,
          sideMenuOpen: true,
          isOnMap: false,
        ),
        AndroidShellBackStep.closeSideMenu,
      );
    });

    test('rota fora do mapa volta para /map', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: false,
          sideMenuOpen: false,
          isOnMap: false,
        ),
        AndroidShellBackStep.goToMap,
      );
    });

    test('mapa sem overlay pode sair do app', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: false,
          sideMenuOpen: false,
          isOnMap: true,
        ),
        AndroidShellBackStep.exitApp,
      );
    });
  });

  group('AppShell Voltar Android', () {
    testWidgets('iOS não envolve PopScope', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await _pumpAppShell(tester);
      expect(popScopeFinder(), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Android envolve PopScope com canPop false', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await _pumpAppShell(tester);
      final popScope = tester.widget<PopScope>(popScopeFinder());
      expect(popScope.canPop, isFalse);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets(
      'isModalOpen stale true + mapa sem modal não entra em loop e não maybePop no raiz',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        var systemPopCalls = 0;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'SystemNavigator.pop') {
              systemPopCalls++;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final container = await _pumpAppShell(tester);
        container.read(isModalOpenProvider.notifier).state = true;
        await tester.pump();

        final shellContext = tester.element(find.byType(AppShell));
        final rootNavigator = Navigator.of(shellContext);
        final shellNavigator = findDescendantNavigatorState(shellContext);
        expect(shellNavigator, isNotNull);
        expect(identical(rootNavigator, shellNavigator), isFalse);
        expect(shellNavigator!.canPop(), isFalse);
        expect(rootNavigator.canPop(), isFalse);

        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(container.read(isModalOpenProvider), isFalse);
        expect(find.byType(AppShell), findsOneWidget);
        expect(systemPopCalls, 1);
        expect(rootNavigator.canPop(), isFalse);
        debugDefaultTargetPlatformOverride = null;
      },
    );

    testWidgets('check-in aberto: Voltar fecha o sheet e não sai do app', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      var systemPopCalls = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') {
            systemPopCalls++;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final container = await _pumpAppShell(tester);
      final mapContext = tester.element(find.text('mapa-android-back'));
      container.read(isModalOpenProvider.notifier).state = true;

      showModalBottomSheet<void>(
        context: mapContext,
        builder: (_) => const SizedBox(
          height: 120,
          child: Center(child: Text('check-in-aberto')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('check-in-aberto'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('check-in-aberto'), findsNothing);
      expect(find.byType(AppShell), findsOneWidget);
      expect(find.text('mapa-android-back'), findsOneWidget);
      expect(systemPopCalls, 0);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}

Future<ProviderContainer> _pumpAppShell(WidgetTester tester) async {
  final router = GoRouter(
    initialLocation: AppRoutes.map,
    routes: [
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.map,
            builder: (context, state) => Consumer(
              builder: (context, ref, _) {
                ref.watch(isModalOpenProvider);
                ref.watch(mapSheetStateProvider);
                ref.watch(pendingOccurrenceLocationProvider);
                return const Scaffold(
                  body: Center(child: Text('mapa-android-back')),
                );
              },
            ),
          ),
        ],
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionControllerProvider.overrideWith(
          _AuthenticatedSessionController.new,
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(AppShell)));
}
