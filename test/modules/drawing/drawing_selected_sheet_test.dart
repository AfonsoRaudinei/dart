import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/repositories/i_clients_repository.dart';
import 'package:soloforte_app/modules/drawing/infra/clients/i_clients_repository_provider.dart';
import 'package:soloforte_app/modules/drawing/presentation/coordinators/drawing_close_coordinator.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';
import 'package:soloforte_app/modules/drawing/presentation/widgets/drawing_sheet.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_state.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_feature_actions_mode.dart';

import '../../support/bounded_pump.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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

  testWidgets(
    'fecha explicitamente e salva vínculo no painel sem sheet aninhado',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = _DrawingRepository(_feature());
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );
      var closeCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            drawingClientsRepositoryProvider.overrideWithValue(
              _ClientsRepository(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 1000,
                child: DrawingSheet(
                  controller: controller,
                  onClose: () => closeCount++,
                ),
              ),
            ),
          ),
        ),
      );
      await pumpSettleBounded(tester);

      await tester.tap(find.text('Vincular / editar dados'));
      await pumpSettleBounded(tester);
      expect(find.text('Cliente'), findsOneWidget);
      expect(find.text('Fazenda'), findsOneWidget);
      expect(find.text('Salvar'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);

      final clientSearch = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Buscar cliente',
      );
      await tester.ensureVisible(clientSearch);
      await tester.enterText(clientSearch, 'Cliente');
      await pumpSettleBounded(tester);
      await tester.tap(find.text('Cliente Real'));
      await pumpSettleBounded(tester);

      final farmSearch = find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.hintText == 'Buscar fazenda / grupo',
      );
      await tester.ensureVisible(farmSearch);
      await tester.enterText(farmSearch, 'Fazenda');
      await pumpSettleBounded(tester);
      await tester.tap(find.text('Fazenda Real'));
      await pumpSettleBounded(tester);

      await tester.tap(find.text('Salvar'));
      await pumpSettleBounded(tester);

      expect(controller.selectedFeature!.properties.clienteId, 'client-1');
      expect(controller.selectedFeature!.properties.fazendaId, 'farm-1');
      expect(find.text('Talhão salvo. Bom trabalho no campo!'), findsOneWidget);
      expect(repository.saved.last.properties.clienteId, 'client-1');
      expect(repository.saved.last.properties.fazendaId, 'farm-1');

      await tester.tap(find.byKey(const Key('drawing_sheet_close')));
      await pumpSettleBounded(tester);
      expect(closeCount, 1);
      expect(controller.selectedFeature, isNull);
      expect(controller.currentState, DrawingState.idle);
    },
  );

  testWidgets('edicao de dados usa voltar e mantem o desenho selecionado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _DrawingRepository(_feature());
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _ClientsRepository(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 1000,
              child: DrawingSheet(controller: controller),
            ),
          ),
        ),
      ),
    );
    await pumpSettleBounded(tester);

    await tester.tap(find.text('Vincular / editar dados'));
    await pumpSettleBounded(tester);

    expect(find.byKey(const Key('drawing_sheet_back')), findsOneWidget);
    expect(find.text('Cliente'), findsOneWidget);

    await tester.tap(find.byKey(const Key('drawing_sheet_back')));
    await pumpSettleBounded(tester);

    expect(find.byKey(const Key('drawing_sheet_back')), findsNothing);
    expect(find.text('Cliente'), findsNothing);
    expect(controller.selectedFeature, isNotNull);
    expect(controller.currentState, DrawingState.selected);
    expect(
      find.byKey(const Key('drawing_selected_sticky_footer')),
      findsOneWidget,
    );
  });

  testWidgets('acao explicita sai da selecao e fecha o painel', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _DrawingRepository(_feature());
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );
    var closeCount = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _ClientsRepository(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 1200,
              child: DrawingSheet(
                controller: controller,
                onClose: () => closeCount++,
              ),
            ),
          ),
        ),
      ),
    );
    await pumpSettleBounded(tester);

    expect(
      find.byKey(const Key('drawing_selected_sticky_footer')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('drawing_selected_exit_button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('drawing_selected_exit_button')));
    await pumpSettleBounded(tester);

    expect(closeCount, 1);
    expect(controller.selectedFeature, isNull);
    expect(controller.currentState, DrawingState.idle);
  });

  testWidgets('x durante edicao de dados encerra o contexto inteiro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _DrawingRepository(_feature());
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );
    var closeCount = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _ClientsRepository(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 1000,
              child: DrawingSheet(
                controller: controller,
                onClose: () => closeCount++,
              ),
            ),
          ),
        ),
      ),
    );
    await pumpSettleBounded(tester);

    await tester.tap(find.text('Vincular / editar dados'));
    await pumpSettleBounded(tester);

    expect(find.byKey(const Key('drawing_sheet_back')), findsOneWidget);
    expect(find.text('Cliente'), findsOneWidget);

    await tester.tap(find.byKey(const Key('drawing_sheet_close')));
    await pumpSettleBounded(tester);

    expect(closeCount, 1);
    expect(controller.selectedFeature, isNull);
    expect(controller.currentState, DrawingState.idle);
    expect(find.text('Cliente'), findsNothing);
  });

  testWidgets(
    'rodape fixo permanece visivel mesmo com rolagem no modo selecionado',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = _DrawingRepository(_feature());
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            drawingClientsRepositoryProvider.overrideWithValue(
              _ClientsRepository(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 700,
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );
      await pumpSettleBounded(tester);

      expect(
        find.byKey(const Key('drawing_selected_sticky_footer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('drawing_selected_edit_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('drawing_selected_exit_button')),
        findsOneWidget,
      );

      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -600),
      );
      await pumpSettleBounded(tester);

      expect(
        find.byKey(const Key('drawing_selected_sticky_footer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('drawing_selected_edit_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('drawing_selected_exit_button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'cancelar edicao descarta alteracoes e retorna ao talhao selecionado',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = _DrawingRepository(_feature());
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            drawingClientsRepositoryProvider.overrideWithValue(
              _ClientsRepository(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 900,
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );
      await pumpSettleBounded(tester);

      await tester.tap(find.byKey(const Key('drawing_selected_edit_button')));
      await pumpSettleBounded(tester);

      expect(controller.currentState, DrawingState.editing);
      expect(
        find.byKey(const Key('drawing_edit_cancel_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('drawing_edit_cancel_button')));
      await pumpSettleBounded(tester);

      expect(controller.currentState, DrawingState.selected);
      expect(controller.selectedFeature, isNotNull);
      expect(
        find.byKey(const Key('drawing_selected_sticky_footer')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'x com alteracoes pendentes nao descarta nem fecha (fluxo 1A)',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = _DrawingRepository(_feature());
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );
      var closeCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            drawingClientsRepositoryProvider.overrideWithValue(
              _ClientsRepository(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 900,
                child: DrawingSheet(
                  controller: controller,
                  onClose: () => closeCount++,
                ),
              ),
            ),
          ),
        ),
      );
      await pumpSettleBounded(tester);

      await tester.tap(find.byKey(const Key('drawing_selected_edit_button')));
      await pumpSettleBounded(tester);

      controller.moveVertex(0, 0, const LatLng(-9.995, -47.995));
      await pumpSettleBounded(tester);
      expect(controller.hasPendingEditChanges, isTrue);

      await tester.tap(find.byKey(const Key('drawing_sheet_close')));
      await pumpSettleBounded(tester);

      expect(find.text('Descartar alterações?'), findsNothing);
      expect(closeCount, 0);
      expect(controller.currentState, DrawingState.editing);
      expect(controller.hasPendingEditChanges, isTrue);
    },
  );

  testWidgets('snackbar de exclusao exibe DESFAZER e botao fechar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _DrawingRepository(_feature());
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _ClientsRepository(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 1200,
              child: DrawingSheet(controller: controller),
            ),
          ),
        ),
      ),
    );
    await pumpSettleBounded(tester);

    await _deleteSelectedField(tester);

    expect(find.text('"Talhão Norte" removido'), findsOneWidget);
    expect(find.text('DESFAZER'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(controller.features, isEmpty);

    final closeButton = find.byTooltip('Close');
    await tester.ensureVisible(closeButton);
    await tester.tap(closeButton);
    await pumpSettleBounded(tester);

    expect(find.byType(SnackBar), findsNothing);
    expect(controller.features, isEmpty);
  });

  testWidgets('snackbar de exclusao DESFAZER restaura talhao no controller', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _DrawingRepository(_localOnlyFeature());
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _ClientsRepository(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 1200,
              child: DrawingSheet(controller: controller),
            ),
          ),
        ),
      ),
    );
    await pumpSettleBounded(tester);

    await _deleteSelectedField(tester);
    expect(controller.features, isEmpty);

    await tester.tap(find.byType(SnackBarAction));
    await pumpSettleBounded(tester);

    expect(find.byType(SnackBar), findsNothing);
    expect(controller.features, hasLength(1));
    expect(controller.features.single.properties.nome, 'Talhão Norte');
  });

  testWidgets(
    'trocar painel com alteracoes pendentes pede confirmacao antes de descartar',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = _DrawingRepository(_feature());
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            drawingClientsRepositoryProvider.overrideWithValue(
              _ClientsRepository(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 900,
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );
      await pumpSettleBounded(tester);

      await tester.tap(find.byKey(const Key('drawing_selected_edit_button')));
      await pumpSettleBounded(tester);

      controller.moveVertex(0, 0, const LatLng(-9.995, -47.995));
      await pumpSettleBounded(tester);
      expect(controller.hasPendingEditChanges, isTrue);

      final sheetContext = tester.element(find.byType(DrawingSheet));
      final firstSwitchFuture = DrawingCloseCoordinator.handle(
        sheetContext,
        controller: controller,
        intent: DrawingCloseIntent.switchPanel,
      );
      await pumpSettleBounded(tester);

      expect(find.text('Descartar alterações?'), findsOneWidget);
      expect(controller.currentState, DrawingState.editing);

      await tester.tap(find.text('Continuar editando'));
      await pumpSettleBounded(tester);
      final firstDecision = await firstSwitchFuture;

      expect(find.text('Descartar alterações?'), findsNothing);
      expect(firstDecision.shouldCloseSheet, isFalse);
      expect(controller.currentState, DrawingState.editing);
      expect(controller.hasPendingEditChanges, isTrue);

      final secondSwitchFuture = DrawingCloseCoordinator.handle(
        sheetContext,
        controller: controller,
        intent: DrawingCloseIntent.switchPanel,
      );
      await pumpSettleBounded(tester);

      await tester.tap(find.text('Descartar'));
      await pumpSettleBounded(tester);
      final secondDecision = await secondSwitchFuture;

      expect(secondDecision.shouldCloseSheet, isTrue);
      expect(controller.currentState, DrawingState.selected);
      expect(controller.hasPendingEditChanges, isFalse);
    },
  );
}

Future<void> _deleteSelectedField(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Excluir').last);
  await tester.tap(find.text('Excluir').last);
  await pumpSettleBounded(tester);
  await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
  await pumpSettleBounded(tester);
}

class _DrawingRepository extends DrawingRepository {
  final DrawingFeature initial;
  final List<DrawingFeature> saved = [];

  _DrawingRepository(this.initial);

  @override
  Future<List<DrawingFeature>> getAllFeatures() async => [initial];

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {
    saved.add(feature);
  }
}

class _ClientsRepository implements IClientsRepository {
  @override
  Future<List<Client>> getClients() async => const [
    Client(id: 'client-1', name: 'Cliente Real'),
  ];

  @override
  Future<List<Farm>> getFarms(String clientId) async => const [
    Farm(
      id: 'farm-1',
      clientId: 'client-1',
      name: 'Fazenda Real',
      city: 'Araguaína',
      state: 'TO',
    ),
  ];

  @override
  Future<void> saveFarm(Farm farm, String clientId) async {}
}

DrawingFeature _feature() {
  return _drawingFeature(syncStatus: SyncStatus.synced);
}

DrawingFeature _localOnlyFeature() {
  return _drawingFeature(syncStatus: SyncStatus.local_only);
}

DrawingFeature _drawingFeature({required SyncStatus syncStatus}) {
  final now = DateTime(2026);
  return DrawingFeature(
    id: 'field-1',
    geometry: DrawingPolygon(
      coordinates: const [
        [
          [-48, -10],
          [-47.99, -10],
          [-47.99, -9.99],
          [-48, -10],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: 'Talhão Norte',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'user-1',
      autorTipo: AuthorType.consultor,
      areaHa: 1,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      syncStatus: syncStatus,
    ),
  );
}
