import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/ui/talhao_map_preview.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_property_repository.dart';
import 'package:soloforte_app/modules/produtor/presentation/screens/producer_property_screen.dart';

void main() {
  testWidgets('exibe uma unica acao de cadastrar fazenda', (tester) async {
    await _pumpScreen(tester);

    expect(find.text('Cadastrar fazenda'), findsOneWidget);
    expect(find.byTooltip('Adicionar fazenda'), findsNothing);
  });

  testWidgets('exibe acoes de CRUD e mapa para fazenda e talhao', (
    tester,
  ) async {
    await _pumpScreen(tester);

    expect(find.byTooltip('Editar fazenda'), findsOneWidget);
    expect(find.byTooltip('Excluir fazenda'), findsOneWidget);
    expect(find.byTooltip('Editar talhão'), findsOneWidget);
    expect(find.byTooltip('Excluir talhão'), findsOneWidget);
    expect(find.text('Desenhar ou importar KML/KMZ'), findsOneWidget);
    expect(find.text('12,30 ha • com mapa'), findsOneWidget);
  });

  testWidgets('fazenda do consultor entra em Minha área', (tester) async {
    await _pumpScreen(tester, dashboard: _linkedDashboard());

    expect(find.text('Nenhuma fazenda cadastrada ainda.'), findsNothing);
    expect(find.text('Terra Viva'), findsWidgets);
    expect(find.byType(TalhaoMapPreviewWidget), findsOneWidget);
    expect(
      find.text('Talhão 1 - 94,81 ha', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Terra Viva', skipOffstage: false), findsOneWidget);
    expect(find.text('Cadastrar fazenda'), findsOneWidget);
    expect(find.byTooltip('Editar fazenda'), findsNothing);
  });

  testWidgets('ver no mapa abre o talhão do vínculo sem modo desenho', (
    tester,
  ) async {
    Uri? opened;
    await _pumpScreen(
      tester,
      dashboard: _linkedDashboard(),
      onMap: (uri) => opened = uri,
    );

    await tester.ensureVisible(find.byTooltip('Editar no mapa'));
    await tester.tap(find.byTooltip('Editar no mapa'));
    await tester.pumpAndSettle();

    expect(opened?.queryParameters['modo'], 'vinculo');
    expect(opened?.queryParameters['drawingId'], 'field-1');
    expect(opened?.queryParameters['fazendaId'], 'farm-tv');
    expect(opened?.queryParameters['clienteId'], 'client-jonathan');
    expect(opened.toString(), isNot(contains('modo=desenho')));
  });

  testWidgets('talhão recebido oferece NDVI, edição e exportação', (
    tester,
  ) async {
    Uri? opened;
    await _pumpScreen(
      tester,
      dashboard: _linkedDashboard(),
      onMap: (uri) => opened = uri,
    );

    expect(find.byTooltip('Editar no mapa'), findsOneWidget);
    expect(find.byTooltip('Exportar KML'), findsOneWidget);
    expect(find.byTooltip('Excluir talhão'), findsNothing);

    await tester.ensureVisible(find.byTooltip('Ver NDVI'));
    await tester.tap(find.byTooltip('Ver NDVI'));
    await tester.pumpAndSettle();

    expect(opened?.queryParameters['modo'], 'vinculo');
    expect(opened?.queryParameters['drawingId'], 'field-1');
    expect(opened?.queryParameters['ndvi'], '1');
  });

  testWidgets('com mais de uma fazenda os cards começam fechados', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      dashboard: _linkedDashboard(withSecondFarm: true),
    );

    expect(find.byType(TalhaoMapPreviewWidget), findsNothing);
    expect(find.text('Talhão 1', skipOffstage: false), findsNothing);
    expect(find.text('1 talhão', skipOffstage: false), findsNWidgets(2));

    await tester.ensureVisible(find.text('Terra Viva'));
    await tester.tap(find.text('Terra Viva'));
    await tester.pumpAndSettle();

    expect(find.byType(TalhaoMapPreviewWidget), findsOneWidget);
    expect(find.text('Talhão sem contorno'), findsNothing);
  });

  testWidgets('talhão sem contorno desenhável vira linha', (tester) async {
    await _pumpScreen(
      tester,
      dashboard: _linkedDashboard(withSecondFarm: true),
    );

    await tester.ensureVisible(find.text('Morro Verde'));
    await tester.tap(find.text('Morro Verde'));
    await tester.pumpAndSettle();

    expect(find.text('Talhão sem contorno'), findsOneWidget);
    expect(find.byType(TalhaoMapPreviewWidget), findsNothing);
  });

  testWidgets('com vínculo, token vai ao fim e seções ficam recolhidas', (
    tester,
  ) async {
    await _pumpScreen(tester, dashboard: _linkedDashboard());

    final consultant = find.text('Dados do consultor', skipOffstage: false);
    final token = find.text('Vincular propriedade', skipOffstage: false);
    expect(
      tester.getTopLeft(token).dy,
      greaterThan(tester.getTopLeft(consultant).dy),
    );
    expect(find.text('Ocorrências (0)', skipOffstage: false), findsOneWidget);
    expect(
      find.text('Nenhuma ocorrência liberada.', skipOffstage: false),
      findsNothing,
    );
  });
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  ProducerPropertyDashboard? dashboard,
  void Function(Uri uri)? onMap,
}) async {
  _ignoreTileErrors();
  final router = GoRouter(
    initialLocation: AppRoutes.producerProperty,
    routes: [
      GoRoute(
        path: AppRoutes.producerProperty,
        builder: (_, __) => const ProducerPropertyScreen(),
      ),
      GoRoute(
        path: AppRoutes.map,
        builder: (_, state) {
          onMap?.call(state.uri);
          return const Scaffold(body: Text('Mapa'));
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  SharedPreferences.setMockInitialValues({});
  final preferences = PreferencesService(await SharedPreferences.getInstance());

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferencesServiceProvider.overrideWithValue(preferences),
        producerPropertyDashboardProvider.overrideWith(
          (ref) async => dashboard ?? _dashboard(),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

/// Sem rede no teste, o satélite das prévias responde 400.
void _ignoreTileErrors() {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.library == 'image resource service') return;
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
}

ProducerPropertyDashboard _dashboard() {
  return const ProducerPropertyDashboard(
    ownProperty: ProducerOwnProperty(
      clientId: 'producer-client-1',
      name: 'Produtor Teste',
      email: 'produtor@soloforte.app',
      farms: [
        ProducerOwnFarm(
          id: 'farm-1',
          name: 'Retiro',
          city: 'Nova Rosalândia',
          state: 'TO',
          areaHa: 2800,
          fields: [
            ProducerOwnField(
              id: 'field-1',
              name: 'Talhão 01',
              areaHa: 12.3,
              hasGeometry: true,
            ),
          ],
        ),
      ],
    ),
    linkedClients: [],
  );
}

ProducerPropertyDashboard _linkedDashboard({bool withSecondFarm = false}) {
  return ProducerPropertyDashboard(
    ownProperty: const ProducerOwnProperty(
      clientId: 'producer-client-1',
      name: 'Jonathan Pereira dos Santos',
      email: 'jonathan.terraviva@gmail.com',
      farms: [],
    ),
    linkedClients: [
      ProducerLinkedClient(
        link: ProducerClientLink(
          id: 'link-1',
          consultorUserId: 'consultor-1',
          clientId: 'client-jonathan',
          producerUserId: 'producer-client-1',
          status: 'active',
          expiresAt: DateTime.now().add(const Duration(days: 30)),
          usedAt: DateTime.utc(2026, 11, 14),
          createdAt: DateTime.utc(2026, 11, 14),
          updatedAt: DateTime.utc(2026, 11, 14),
        ),
        name: 'Jonathan Pereira dos Santos',
        phone: null,
        email: null,
        city: 'Pium',
        state: 'TO',
        farms: [
          if (withSecondFarm)
            const ProducerLinkedFarm(
              id: 'farm-mv',
              name: 'Morro Verde',
              city: 'Pugmil',
              state: 'TO',
              areaHa: 10,
              fields: [
                ProducerLinkedField(
                  id: 'field-2',
                  name: 'Talhão sem contorno',
                  areaHa: 10,
                ),
              ],
            ),
          const ProducerLinkedFarm(
            id: 'farm-tv',
            name: 'Terra Viva',
            city: 'Pium',
            state: 'TO',
            areaHa: 200,
            fields: [
              ProducerLinkedField(
                id: 'field-1',
                name: 'Talhão 1',
                areaHa: 94.806,
                geometryJson:
                    '{"type":"Polygon","coordinates":'
                    '[[[-48.9,-10.1],[-48.8,-10.1],[-48.8,-10.2],[-48.9,-10.1]]]}',
                fromDrawing: true,
              ),
            ],
          ),
        ],
        reports: const [],
      ),
    ],
  );
}
