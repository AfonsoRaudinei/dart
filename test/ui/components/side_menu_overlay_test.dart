import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/core/services/connectivity_service.dart';
import 'package:soloforte_app/core/services/sync_orchestrator.dart';
import 'package:soloforte_app/core/services/sync_service.dart';
import 'package:soloforte_app/core/state/side_menu_state.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/plano_cache_unavailable_exception.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:soloforte_app/modules/settings/domain/entities/user_profile.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';
import 'package:soloforte_app/modules/agenda/presentation/providers/agenda_provider.dart';
import 'package:soloforte_app/modules/agenda/presentation/providers/agenda_state.dart';
import 'package:soloforte_app/ui/components/side_menu_overlay.dart';
import 'package:soloforte_app/ui/components/side_menu_quick_access.dart';

void main() {
  group('SideMenuOverlay', () {
    testWidgets('produtor vê apenas as áreas permitidas', (tester) async {
      await _pumpSideMenu(tester, profile: _profile(role: 'produtor'));

      expect(find.text('Feedback'), findsOneWidget);
      expect(find.text('Clima'), findsNothing);
      expect(find.text('Configurações'), findsOneWidget);
      expect(find.text('Minha propriedade'), findsOneWidget);
      expect(find.text('Meu Plano'), findsOneWidget);
      expect(find.text('Sincronizar agora'), findsNothing);
      expect(find.byKey(const Key('side_menu_sync_button')), findsOneWidget);
      expect(find.text('Agenda'), findsNothing);
      expect(find.text('Clientes'), findsNothing);
      expect(find.text('Receber código'), findsNothing);
      expect(find.text('Relatórios'), findsOneWidget);
      expect(find.text('Carteira'), findsNothing);
      expect(find.text('Resumo da lavoura'), findsNothing);
      expect(find.text('Estádios'), findsNothing);
      expect(find.text('Fases da soja'), findsNothing);
      expect(find.text('ACESSO RÁPIDO'), findsNothing);
      expect(find.text('Ir para local'), findsNothing);
    });

    testWidgets('consultor vê um único acesso rápido, sem atalhos fixos', (
      tester,
    ) async {
      await _pumpSideMenu(
        tester,
        profile: _profile(role: 'consultor'),
        role: UserRole.consultor,
      );

      expect(find.text('Agenda'), findsOneWidget);
      expect(find.byKey(const Key('side_menu_greeting')), findsOneWidget);
      expect(find.text('Nenhuma visita pendente hoje'), findsOneWidget);
      expect(find.text('Clientes'), findsWidgets);
      expect(find.text('Receber código'), findsNothing);
      expect(find.text('Relatórios'), findsWidgets);
      expect(find.text('Carteira'), findsWidgets);
      expect(find.text('Resumo da lavoura'), findsOneWidget);
      expect(find.text('Pragas, visitas e talhões'), findsOneWidget);
      expect(find.text('Estádios'), findsOneWidget);
      expect(find.text('Fases da soja'), findsOneWidget);
      expect(AppRoutes.getLevel(AppRoutes.painel), RouteLevel.l1);
      expect(find.text('Nova Visita'), findsOneWidget);
      expect(find.text('Novo Cliente'), findsOneWidget);
      expect(find.text('ACESSO RÁPIDO'), findsOneWidget);
      expect(find.text('Atalhos'), findsNothing);
      expect(find.text('Foco no que importa'), findsNothing);
      expect(find.text('Ir para local'), findsNothing);
      expect(
        find.byKey(const Key('side_menu_quick_access_edit')),
        findsOneWidget,
      );
    });

    testWidgets('consultor abre o Painel pelo menu', (tester) async {
      final router = await _pumpSideMenu(
        tester,
        profile: _profile(role: 'consultor'),
        role: UserRole.consultor,
      );

      await tester.tap(find.text('Resumo da lavoura'));
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.painel,
      );
    });

    testWidgets('consultor abre os Estádios pelo menu', (tester) async {
      final router = await _pumpSideMenu(
        tester,
        profile: _profile(role: 'consultor'),
        role: UserRole.consultor,
      );

      await tester.tap(find.text('Estádios'));
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.estadios,
      );
    });

    for (final testCase in [
      (
        key: const Key('side_menu_quick_visitas'),
        expectedUri: AppRoutes.agenda,
      ),
      (
        key: const Key('side_menu_quick_clientes'),
        expectedUri: AppRoutes.clients,
      ),
      (
        key: const Key('side_menu_quick_carteira'),
        expectedUri: AppRoutes.carteira,
      ),
      (
        key: const Key('side_menu_quick_relatorios'),
        expectedUri: AppRoutes.reports,
      ),
      (
        key: const Key('side_menu_quick_nova_visita'),
        expectedUri: '${AppRoutes.agenda}?novoEvento=true',
      ),
      (
        key: const Key('side_menu_quick_novo_cliente'),
        expectedUri: AppRoutes.clientNew,
      ),
    ]) {
      testWidgets('${testCase.key} navega para ${testCase.expectedUri}', (
        tester,
      ) async {
        final router = await _pumpSideMenu(
          tester,
          profile: _profile(role: 'consultor'),
          role: UserRole.consultor,
        );

        await _tapQuickAction(tester, find.byKey(testCase.key));

        expect(
          router.routerDelegate.currentConfiguration.uri.toString(),
          testCase.expectedUri,
        );
      });
    }

    testWidgets('consultor tira um atalho e a escolha fica salva', (
      tester,
    ) async {
      await _pumpSideMenu(
        tester,
        profile: _profile(role: 'consultor'),
        role: UserRole.consultor,
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('side_menu_quick_access_edit')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('side_menu_quick_access_edit')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('side_menu_quick_access_toggle_nova_visita')),
      );
      await tester.pumpAndSettle();

      Navigator.of(
        tester.element(find.byType(SideMenuQuickAccessEditor)),
      ).pop();
      await tester.pumpAndSettle();

      expect(find.text('Nova Visita'), findsNothing);
      expect(find.text('Novo Cliente'), findsOneWidget);

      final saved = (await SharedPreferences.getInstance()).getStringList(
        sideMenuQuickAccessStorageKey('test-user'),
      );
      expect(saved, isNot(contains('nova_visita')));
      expect(saved, contains('novo_cliente'));
    });

    testWidgets(
      'acesso rápido cabe ou fica alcançável com fonte 1.3 em tela baixa',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await _pumpSideMenu(
          tester,
          size: const Size(360, 640),
          profile: _profile(role: 'consultor'),
          role: UserRole.consultor,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('ACESSO RÁPIDO'), findsOneWidget);

        final menuScroll = find.byKey(const Key('side_menu_scroll'));
        await tester.scrollUntilVisible(
          find.byKey(const Key('side_menu_quick_nova_visita')),
          180,
          scrollable: find.descendant(
            of: menuScroll,
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();

        final tile = tester.getRect(
          find.byKey(const Key('side_menu_quick_nova_visita')),
        );
        final footer = tester.getRect(find.text('Inteligência Agronômica'));
        expect(tile.bottom, lessThanOrEqualTo(footer.top + 0.5));
        expect(find.text('Nova Visita'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('não gera overflow em tela estreita', (tester) async {
      await _pumpSideMenu(
        tester,
        size: const Size(320, 568),
        profile: _profile(role: 'consultor'),
        role: UserRole.consultor,
      );

      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const Key('side_menu_quick_access_edit')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('side_menu_quick_access_edit')),
        findsOneWidget,
      );
      expect(find.text('Ir para local'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final testCase in [
      (
        name: 'rede',
        error: const SocketException('Failed host lookup'),
        subtitle: 'Sem conexão',
      ),
      (
        name: 'sessão',
        error: const AuthException('JWT expired'),
        subtitle: 'Sessão expirada — toque para abrir',
      ),
      (
        name: 'genérico',
        error: const PlanoCacheUnavailableException(expired: false),
        subtitle: 'Toque para tentar de novo',
      ),
    ]) {
      testWidgets(
        'Meu Plano em erro (${testCase.name}) mostra subtítulo e abre o módulo',
        (tester) async {
          var loads = 0;
          final router = await _pumpSideMenu(
            tester,
            profile: _profile(role: 'produtor'),
            planoOverride: (ref) async {
              loads++;
              throw testCase.error;
            },
          );

          expect(find.text('Meu Plano'), findsOneWidget);
          expect(find.text(testCase.subtitle), findsOneWidget);
          final loadsBefore = loads;

          await _tapQuickAction(tester, find.text('Meu Plano'));

          expect(find.text('meu-plano-destino'), findsOneWidget);
          expect(
            router
                .routerDelegate
                .currentConfiguration
                .matches
                .last
                .matchedLocation,
            AppRoutes.meuPlano,
          );
          expect(loads, greaterThan(loadsBefore));
        },
      );
    }

    testWidgets('sincronizando mostra o progresso e esconde o ícone', (
      tester,
    ) async {
      final sync = _CountingSyncService();
      await _pumpSideMenu(
        tester,
        profile: _profile(role: 'produtor'),
        isSyncing: true,
        syncService: sync,
        settle: false,
      );

      final button = find.byKey(const Key('side_menu_sync_button'));
      expect(button, findsOneWidget);
      expect(
        find.descendant(
          of: button,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: button, matching: find.byIcon(Icons.sync_rounded)),
        findsNothing,
      );
      expect(find.byKey(const Key('side_menu_sync_error_dot')), findsNothing);
      expect(sync.syncCalls, 0);
    });

    testWidgets('erro da última sync mostra o ponto no ícone', (tester) async {
      await _pumpSideMenu(
        tester,
        profile: _profile(role: 'produtor'),
        syncError: 'falhou',
      );

      expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
      expect(find.byKey(const Key('side_menu_sync_error_dot')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets(
      'abrir o menu não sincroniza e o toque online dispara uma vez',
      (tester) async {
        final sync = _CountingSyncService();
        await _pumpSideMenu(
          tester,
          profile: _profile(role: 'produtor'),
          syncService: sync,
          online: true,
        );

        expect(sync.syncCalls, 0);
        expect(find.byIcon(Icons.sync_rounded), findsOneWidget);

        await tester.tap(find.byKey(const Key('side_menu_sync_button')));
        await tester.pump();

        expect(sync.syncCalls, 1);
        expect(find.text('Sincronização iniciada'), findsOneWidget);
        await tester.pumpAndSettle();
      },
    );

    testWidgets('toque offline não sincroniza e avisa a falta de conexão', (
      tester,
    ) async {
      final sync = _CountingSyncService();
      await _pumpSideMenu(
        tester,
        profile: _profile(role: 'produtor'),
        syncService: sync,
        online: false,
      );

      expect(sync.syncCalls, 0);
      await tester.tap(find.byKey(const Key('side_menu_sync_button')));
      await tester.pump();

      expect(sync.syncCalls, 0);
      expect(
        find.text('Sem conexão — sincroniza quando voltar online'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });

    test('decode do acesso rápido ignora id desconhecido', () {
      expect(decodeSideMenuQuickAccess(null), SideMenuQuickAction.values);
      expect(decodeSideMenuQuickAccess(const []), isEmpty);
      expect(
        decodeSideMenuQuickAccess(const ['clientes', 'nope', 'clientes']),
        [SideMenuQuickAction.clientes],
      );
    });
  });
}

Future<void> _tapQuickAction(WidgetTester tester, Finder action) async {
  final menuScroll = find
      .descendant(
        of: find.byType(SideMenuOverlay),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(action, 160, scrollable: menuScroll);
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

Future<GoRouter> _pumpSideMenu(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  String initialLocation = AppRoutes.map,
  UserProfile? profile,
  UserRole role = UserRole.produtor,
  Future<UserPlan> Function(Ref ref)? planoOverride,
  bool isSyncing = false,
  String? syncError,
  bool online = true,
  _CountingSyncService? syncService,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final settingsRepository = SettingsRepository(preferences);
  final countingSync = syncService ?? _CountingSyncService();
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: AppRoutes.map, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.agenda, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.clientNew, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.clients, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.carteira, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.reports, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.painel, builder: (_, __) => const _MenuHost()),
      GoRoute(path: AppRoutes.estadios, builder: (_, __) => const _MenuHost()),
      GoRoute(
        path: AppRoutes.meuPlano,
        builder: (_, __) => const Scaffold(body: Text('meu-plano-destino')),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sideMenuOpenProvider.overrideWith((ref) => true),
        agendaProvider.overrideWith(_FakeAgenda.new),
        preferencesServiceProvider.overrideWithValue(
          PreferencesService(preferences),
        ),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        currentUserProfileProvider.overrideWith((ref) async => profile),
        currentUserRoleProvider.overrideWith((ref) => role),
        planoAtivoProvider.overrideWith(
          planoOverride ?? (ref) async => UserPlan.free(userId: 'test-user'),
        ),
        manualSyncProvider.overrideWith((ref) async {
          await ref.read(syncServiceProvider).sync();
        }),
        syncServiceProvider.overrideWith((ref) => countingSync),
        syncOrchestratorProvider.overrideWith(
          (ref) => _FakeSyncOrchestrator(
            ref,
            syncing: isSyncing,
            syncError: syncError,
          ),
        ),
        connectivityStateProvider.overrideWith((ref) => Stream.value(online)),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }

  return router;
}

UserProfile _profile({required String role}) {
  return UserProfile(
    id: 'test-user',
    email: 'test@soloforte.app',
    fullName: 'Teste',
    phone: '(63) 99999-9999',
    role: role,
    photoUrl: null,
    creaNumber: role == 'consultor' ? '123456' : null,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

class _MenuHost extends StatelessWidget {
  const _MenuHost();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Stack(children: [SideMenuOverlay()]));
  }
}

/// Orquestrador sem observers: o real arma Timer de 15 min e escuta rede.
class _FakeSyncOrchestrator extends SyncOrchestrator {
  _FakeSyncOrchestrator(super.ref, {required this.syncing, this.syncError})
    : super(enableObservers: false);

  final bool syncing;
  final String? syncError;

  @override
  bool get isSyncing => syncing;

  @override
  String? get lastError => syncError;
}

/// Não chama o construtor de [SyncService] (ele escuta a conectividade).
class _CountingSyncService implements SyncService {
  int syncCalls = 0;

  @override
  Future<void> sync() async {
    syncCalls++;
  }

  @override
  void dispose() {}
}

/// Agenda vazia, sem repositório/sessão reais.
class _FakeAgenda extends Agenda {
  @override
  AgendaState build() => const AgendaState();
}
