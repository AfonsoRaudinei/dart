import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_series_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/domain/field_evolution_aggregate.dart';
import 'package:soloforte_app/core/domain/field_evolution_series.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_evolution.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_models.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_providers.dart';
import 'package:soloforte_app/modules/dashboard/presentation/painel_evolution_section.dart';
import 'package:soloforte_app/modules/dashboard/presentation/widgets/stage_rhythm_chart.dart';

final _period = EvolutionPeriod(
  start: DateTime(2026, 11, 21),
  end: DateTime(2026, 12, 20),
);

PainelEvolution _evolution({
  bool safra = true,
  DateTime? emergencia,
  String crop = 'Soja',
  bool withData = true,
}) {
  final field = FieldSummary(
    id: 'a',
    name: 'Talhão Norte',
    farmId: 'f1',
    crop: crop,
    dataEmergencia: emergencia,
  );
  final series = !withData
      ? const <FieldEvolutionSeries>[]
      : buildFieldEvolutionSeries(
          period: _period,
          fields: [field],
          occurrences: [
            OccurrenceSummary(
              id: 'o1',
              type: 'doenca',
              description: '',
              registradaEm: DateTime(2026, 12, 2),
              fieldId: 'a',
              severity: 'alto',
              estadioFenologico: 'V4',
            ),
            OccurrenceSummary(
              id: 'o2',
              type: 'insetos',
              description: '',
              registradaEm: DateTime(2026, 12, 15),
              fieldId: 'a',
              estadioFenologico: 'R1',
            ),
          ],
          ndviByField: {
            'a': [
              NdviPointSummary(
                imageDate: DateTime(2026, 12, 10),
                ndviMean: 0.7,
                ndviMin: 0.2,
                ndviMax: 0.9,
                source: 'sentinel',
              ),
            ],
          },
        );
  return PainelEvolution(
    option: PainelPeriodOption.d30,
    period: _period,
    series: series,
    focusByField: const {'a': FieldFocus(lat: -15.2, lng: -47.1)},
    safraStart: safra ? DateTime(2026, 10, 15) : null,
    currentTotals: const {PestKind.doenca: 1, PestKind.insetos: 1},
    previousTotals: const {PestKind.doenca: 3},
  );
}

void main() {
  late List<PainelPeriodOption> asked;

  Future<void> pump(
    WidgetTester tester,
    PainelEvolution Function(PainelPeriodOption) build, {
    double width = 800,
  }) async {
    tester.view.physicalSize = Size(width, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    asked = [];
    final router = GoRouter(
      initialLocation: AppRoutes.painel,
      routes: [
        GoRoute(
          path: AppRoutes.painel,
          builder: (_, __) => const Scaffold(
            body: SingleChildScrollView(
              child: PainelEvolutionSection(clientId: 'c1'),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.map,
          builder: (_, state) => Text('mapa ${state.uri.query}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painelEvolutionProvider.overrideWith((ref, key) async {
            asked.add(key.option);
            return build(key.option);
          }),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mostra período, barras, tendência, mapa de calor e talhão', (
    tester,
  ) async {
    await pump(tester, (_) => _evolution(emergencia: DateTime(2026, 10, 25)));

    expect(find.byKey(const Key('painel_evolucao')), findsOneWidget);
    expect(find.byKey(const Key('painel_evolucao_talhoes')), findsOneWidget);
    expect(find.byKey(const Key('painel_periodo_d30')), findsOneWidget);
    expect(find.textContaining('21/11 a 20/12'), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('1 ↓ antes 3'), findsOneWidget);
    expect(find.text('1 ↑ antes 0'), findsOneWidget);
    expect(find.text('Pior nível por talhão e semana'), findsOneWidget);
    expect(find.byKey(const Key('painel_talhao_a')), findsOneWidget);
    // Linha do tempo + ritmo da safra.
    expect(find.byType(LineChart), findsNWidgets(2));
    expect(find.text('Observado'), findsOneWidget);
  });

  testWidgets('trocar o período pede a evolução de novo', (tester) async {
    await pump(tester, (_) => _evolution());

    await tester.tap(find.byKey(const Key('painel_periodo_d7')));
    await tester.pumpAndSettle();

    expect(asked, [PainelPeriodOption.d30, PainelPeriodOption.d7]);
  });

  testWidgets('safra desabilitada sem plantio, com o próximo passo', (
    tester,
  ) async {
    await pump(tester, (_) => _evolution(safra: false));

    final chip = tester.widget<ChoiceChip>(
      find.byKey(const Key('painel_periodo_safra')),
    );
    expect(chip.onSelected, isNull);
    expect(
      find.text('Para ver a safra inteira, informe o plantio no talhão.'),
      findsOneWidget,
    );
  });

  testWidgets('sem emergência o ritmo pede a emergência, sem gráfico', (
    tester,
  ) async {
    await pump(tester, (_) => _evolution());

    expect(
      find.text('Informe a emergência no talhão para ver o ritmo da safra.'),
      findsOneWidget,
    );
    expect(find.byType(LineChart), findsOneWidget);
  });

  testWidgets('sem dado no período mostra o próximo passo', (tester) async {
    await pump(tester, (_) => _evolution(withData: false));

    expect(
      find.text(
        'Nenhuma ocorrência nem imagem NDVI nos talhões deste período.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('painel_evolucao_talhoes')), findsNothing);
    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('Ver no mapa navega com modo=foco', (tester) async {
    await pump(tester, (_) => _evolution());

    await tester.tap(find.text('Ver no mapa'));
    await tester.pumpAndSettle();

    expect(find.textContaining('modo=foco'), findsOneWidget);
  });

  testWidgets('cabe na largura do iPhone sem estourar', (tester) async {
    await pump(
      tester,
      (_) => _evolution(emergencia: DateTime(2026, 10, 25)),
      width: 375,
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('painel_talhao_a')), findsOneWidget);
  });

  testWidgets('gráficos vêm ligados; o botão esconde e mostra de novo', (
    tester,
  ) async {
    await pump(tester, (_) => _evolution());

    expect(find.byKey(const Key('painel_evolucao')), findsOneWidget);
    expect(find.text('Gráficos de evolução'), findsOneWidget);
    final toggle = find.byKey(const Key('painel_evolucao_visivel'));
    expect(tester.widget<Switch>(toggle).value, isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('painel_evolucao')), findsNothing);
    expect(find.byKey(const Key('painel_evolucao_talhoes')), findsNothing);
    expect(find.text('Gráficos de evolução ocultos'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('painel_evolucao')), findsOneWidget);
  });

  test('ritmo só para soja', () {
    final milho = _evolution(crop: 'Milho').series.single;
    expect(
      StageRhythmChart.missingReason(milho),
      'Ritmo da safra só para soja.',
    );
  });
}
