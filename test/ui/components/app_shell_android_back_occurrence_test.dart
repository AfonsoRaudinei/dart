import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/session/session_controller.dart';
import 'package:soloforte_app/core/session/session_models.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/coordinators/occurrence_form_guard.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/models/occurrence_form_draft.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/providers/occurrence_draft_provider.dart';
import 'package:soloforte_app/ui/components/app_shell.dart';
import 'package:soloforte_app/ui/components/map/map_sheet_state.dart';
import 'package:soloforte_app/ui/screens/map/providers/occurrence_form_guard_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _lat = -10.182346;
const _lng = -48.333988;

class _AuthenticatedSessionController extends SessionController {
  @override
  SessionState build() => SessionAuthenticated(
    User.fromJson(const {
      'id': 'user-android-back-occ-1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-07-20T12:00:00.000Z',
      'email': 'android-back-occ@soloforte.app',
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

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  void bindAndroidPlatform() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  testWidgets('Voltar + Descartar limpa o rascunho do pin', (tester) async {
    bindAndroidPlatform();
    final pinKey = OccurrenceFormDraft.pinKeyFor(_lat, _lng);
    final container = await _pumpOccurrenceShell(tester, pinKey);

    _seedDirtyOccurrenceDraft(container, pinKey);
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Descartar ocorrência?'), findsOneWidget);
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();

    expect(container.read(occurrenceDraftProvider(pinKey)), isNull);
    expect(container.read(pendingOccurrenceLocationProvider), isNull);
    expect(container.read(occurrenceFormGuardProvider), isNull);
    expect(container.read(mapSheetStateProvider), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Voltar + Continuar preenchendo não limpa o rascunho', (
    tester,
  ) async {
    bindAndroidPlatform();
    final pinKey = OccurrenceFormDraft.pinKeyFor(_lat, _lng);
    final container = await _pumpOccurrenceShell(tester, pinKey);

    _seedDirtyOccurrenceDraft(container, pinKey);
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Descartar ocorrência?'), findsOneWidget);
    await tester.tap(find.text('Continuar preenchendo'));
    await tester.pumpAndSettle();

    expect(
      container.read(occurrenceDraftProvider(pinKey))?.description,
      'Lagarta no milho',
    );
    expect(container.read(pendingOccurrenceLocationProvider), isNotNull);
    expect(container.read(mapSheetStateProvider)?.isCreatingOccurrence, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });
}

void _seedDirtyOccurrenceDraft(ProviderContainer container, String pinKey) {
  container.read(pendingOccurrenceLocationProvider.notifier).state =
      const LatLng(_lat, _lng);
  container.read(mapSheetStateProvider.notifier).state = const MapSheetState(
    type: MapSheetType.occurrences,
    isCreatingOccurrence: true,
  );
  container.read(occurrenceFormGuardProvider.notifier).state =
      OccurrenceFormGuard()..readIsDirty = () => true;
  container.read(occurrenceDraftProvider(pinKey).notifier).state =
      const OccurrenceFormDraft(description: 'Lagarta no milho');
}

Future<ProviderContainer> _pumpOccurrenceShell(
  WidgetTester tester,
  String pinKey,
) async {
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
                ref.watch(occurrenceFormGuardProvider);
                ref.watch(occurrenceDraftProvider(pinKey));
                return const Scaffold(
                  body: Center(child: Text('mapa-ocorrencia-back')),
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
