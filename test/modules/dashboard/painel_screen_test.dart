import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_aggregate.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_models.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_providers.dart';
import 'package:soloforte_app/modules/dashboard/presentation/painel_screen.dart';
import 'package:soloforte_app/ui/components/smart_button.dart';

void main() {
  final now = DateTime.utc(2026, 6, 1, 12);
  final window = PainelWindow.ending(now);

  Future<void> pump(WidgetTester tester, PainelSnapshot snapshot) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '${AppRoutes.painel}?cliente=c1',
      routes: [
        GoRoute(
          path: AppRoutes.painel,
          builder: (_, __) => const PainelScreen(),
        ),
        GoRoute(
          path: AppRoutes.map,
          builder: (_, __) => const SizedBox.shrink(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painelSnapshotProvider.overrideWith(
            (ref, clientId) async => snapshot,
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mostra as visões quando há dado', (tester) async {
    await pump(
      tester,
      buildPainelSnapshot(
        window: window,
        occurrences: [
          OccurrenceSummary(
            id: 'o1',
            type: 'insetos',
            description: '',
            registradaEm: now.subtract(const Duration(days: 2)),
            fieldId: 'a',
            categoria: 'insetos',
            metricasJson: '{"folha":{"severidade":2}}',
            estadioFenologico: 'R3',
          ),
        ],
        fields: const [
          FieldSummary(
            id: 'a',
            name: 'Talhão Norte',
            farmId: 'f1',
            bbox: [-47.2, -15.3, -47.0, -15.1],
          ),
          FieldSummary(id: 'b', name: 'Talhão Sul', farmId: 'f1'),
        ],
        farms: const [],
        clientId: 'c1',
        clientName: 'Ana',
        visits: [
          VisitSessionSummary(
            id: 'v1',
            producerId: 'c1',
            status: 'finished',
            startTime: now.subtract(const Duration(days: 1)),
            areaId: 'a',
            activityType: 'visitaTecnica',
          ),
        ],
      ),
    );

    expect(find.text('Painel'), findsOneWidget);
    expect(
      find.textContaining('Últimos $kPainelWindowDays dias'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('painel_pragas')), findsOneWidget);
    expect(find.byKey(const Key('painel_estadio')), findsOneWidget);
    expect(find.byKey(const Key('painel_visitas')), findsOneWidget);
    expect(find.byKey(const Key('painel_camadas')), findsOneWidget);
    expect(find.byKey(const Key('painel_dano')), findsOneWidget);
    expect(find.byKey(const Key('painel_sem_visita')), findsOneWidget);
    expect(find.text('Insetos'), findsWidgets);
    expect(find.text('R3'), findsOneWidget);
    expect(find.textContaining('Visita técnica'), findsOneWidget);
    expect(find.text('Talhão Norte'), findsWidgets);
    expect(find.text('Talhão Sul'), findsOneWidget);
    expect(find.text('Satélite'), findsOneWidget);
    expect(find.text('Clima'), findsNothing);
    expect(find.text('Sem aplicação'), findsNothing);
  });

  testWidgets('fonte vazia mostra o próximo passo, sem número inventado', (
    tester,
  ) async {
    await pump(
      tester,
      buildPainelSnapshot(
        window: window,
        occurrences: const [],
        fields: const [],
        farms: const [],
        visits: const [],
        clientId: 'c1',
        clientName: 'Ana',
      ),
    );

    expect(
      find.text(
        'Nenhuma praga, doença ou daninha nestes $kPainelWindowDays dias.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Nenhum estádio registrado nas ocorrências deste período.'),
      findsOneWidget,
    );
    expect(
      find.text('Nenhum talhão cadastrado. Desenhe o talhão para ver a lista.'),
      findsOneWidget,
    );
  });

  testWidgets('erro de ocorrência pede para tentar de novo', (tester) async {
    await pump(
      tester,
      buildPainelSnapshot(
        window: window,
        occurrences: null,
        fields: const [],
        farms: const [],
        visits: const [],
        clientId: 'c1',
        clientName: 'Ana',
        occurrenceError: Exception('base ocupada'),
      ),
    );

    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(
      find.textContaining('Não deu para ler as ocorrências'),
      findsWidgets,
    );
    expect(
      find.text(
        'Nenhuma praga, doença ou daninha nestes $kPainelWindowDays dias.',
      ),
      findsNothing,
    );
  });

  testWidgets('Ver no mapa navega com modo=foco', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final snapshot = buildPainelSnapshot(
      window: window,
      occurrences: [
        OccurrenceSummary(
          id: 'o1',
          type: 'insetos',
          description: '',
          registradaEm: now.subtract(const Duration(days: 1)),
          fieldId: 'a',
          categoria: 'insetos',
          metricasJson: '{"folha":{"severidade":3}}',
        ),
      ],
      fields: const [
        FieldSummary(
          id: 'a',
          name: 'Talhão Norte',
          farmId: 'f1',
          bbox: [-47.2, -15.3, -47.0, -15.1],
        ),
      ],
      farms: const [],
      visits: const [],
      clientId: 'c1',
      clientName: 'Ana',
    );

    String? mapUri;
    final router = GoRouter(
      initialLocation: '${AppRoutes.painel}?cliente=c1',
      routes: [
        GoRoute(
          path: AppRoutes.painel,
          builder: (_, __) => const PainelScreen(),
        ),
        GoRoute(
          path: AppRoutes.map,
          builder: (_, state) {
            mapUri = state.uri.toString();
            return const Scaffold(body: SizedBox(key: Key('stub-map')));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painelSnapshotProvider.overrideWith(
            (ref, clientId) async => snapshot,
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ver no mapa'), findsWidgets);
    await tester.tap(find.text('Insetos'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('stub-map')), findsOneWidget);
    expect(mapUri, contains('modo=foco'));
    expect(mapUri, contains('lat=-15.200000'));
    expect(mapUri, contains('lng=-47.100000'));
  });

  testWidgets('voltar do painel do cliente retorna à lista, depois ao mapa', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: AppRoutes.painel,
      routes: [
        ShellRoute(
          builder: (_, __, child) =>
              Scaffold(body: child, floatingActionButton: const SmartButton()),
          routes: [
            GoRoute(
              path: AppRoutes.painel,
              builder: (_, __) => const PainelScreen(),
            ),
            GoRoute(
              path: AppRoutes.map,
              builder: (_, __) => const SizedBox(key: Key('stub-map')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painelSnapshotProvider.overrideWith(
            (ref, clientId) async => buildPainelSnapshot(
              window: window,
              occurrences: const [],
              fields: const [],
              farms: const [],
              visits: const [],
              clients: const [PainelClientOption(id: 'c1', name: 'Ana')],
              clientId: clientId,
              clientName: clientId == null ? null : 'Ana',
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ana'));
    await tester.pumpAndSettle();
    expect(find.text('Trocar cliente'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.textContaining('Escolha o cliente'), findsOneWidget);
    expect(find.byKey(const Key('stub-map')), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stub-map')), findsOneWidget);
  });
}
