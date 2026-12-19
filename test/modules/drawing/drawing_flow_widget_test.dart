import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';
import 'package:soloforte_app/modules/drawing/presentation/widgets/drawing_sheet.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_state.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/repositories/i_clients_repository.dart';
import 'package:soloforte_app/modules/drawing/infra/clients/i_clients_repository_provider.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_client_provider.dart';

/// Mock repository que não acessa banco de dados
class MockDrawingRepository extends DrawingRepository {
  final savedFeatures = <DrawingFeature>[];

  @override
  Future<List<DrawingFeature>> getAllFeatures() async {
    return List.of(savedFeatures);
  }

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {
    savedFeatures.add(feature);
    return;
  }

  @override
  Future<void> deleteFeature(String id) async {
    return;
  }

  @override
  Future<double> getTotalAreaByClienteId(String clienteId) async {
    return savedFeatures.fold<double>(
      0.0,
      (total, feature) => total + feature.properties.areaHa,
    );
  }

  @override
  Future<void> updateClientAreaTotal(String clientId, double areaTotal) async {}
}

class _FlowClientsRepository implements IClientsRepository {
  static const client = Client(id: 'cli-flow', name: 'Cliente Fluxo');

  @override
  Future<List<Client>> getClients() async => [client];

  @override
  Future<List<Farm>> getFarms(String clientId) async => const [
    Farm(id: 'farm-flow', clientId: 'cli-flow', name: 'Fazenda Fluxo', city: '', state: ''),
  ];

  @override
  Future<void> saveFarm(Farm farm, String clientId) async {}
}

/// ✅ FIX-DRAW-FLOW-02 — Testes de Widget do Fluxo de Desenho
///
/// Valida que o Bottom Sheet fecha corretamente ao selecionar ferramenta
/// e que o estado visual do aplicativo reflete o estado da state machine.
///
/// Este teste BLINDAGEM contra regressões de UI no fluxo crítico.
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

  group('FIX-DRAW-FLOW-02 — DrawingSheet Widget Flow', () {
    testWidgets('✅ Bottom Sheet deve exibir ferramentas', (
      WidgetTester tester,
    ) async {
      // Configurar tela grande para evitar overflow
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Arrange
      final controller = DrawingController(repository: MockDrawingRepository());

      // Act
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Assert — Verificar que as ferramentas estão visíveis
      expect(find.text('Polígono'), findsOneWidget);
      expect(find.text('Livre'), findsOneWidget);
      expect(find.text('Pivô'), findsOneWidget);
      expect(find.text('Importar (KML)'), findsOneWidget);
      expect(find.text('Área Visitada'), findsOneWidget);

      controller.dispose();
    });

    testWidgets('✅ Tap em ferramenta deve ativar o controller', (
      WidgetTester tester,
    ) async {
      // Configurar tela grande para evitar overflow
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Arrange
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(controller.currentState, equals(DrawingState.idle));

      // Act — Tocar no botão "Polígono"
      await tester.tap(find.text('Polígono'));
      await tester.pump(); // Processar tap

      // Assert — Controller deve estar armed
      expect(controller.currentState, equals(DrawingState.armed));
      expect(controller.currentTool, equals(DrawingTool.polygon));

      controller.dispose();
    });

    testWidgets(
      '✅ DrawingSheet anexa ao ScrollController externo quando fornecido',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = DrawingController(
          repository: MockDrawingRepository(),
        );
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  height: 700,
                  child: DrawingSheet(
                    controller: controller,
                    scrollController: scrollController,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(scrollController.hasClients, isTrue);

        controller.dispose();
      },
    );

    testWidgets('🚪 Bottom Sheet fecha ao selecionar ferramenta de desenho', (
      WidgetTester tester,
    ) async {
      // Configurar tela grande
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Arrange
      final controller = DrawingController(repository: MockDrawingRepository());
      bool sheetClosed = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () async {
                      await showModalBottomSheet(
                        context: context,
                        backgroundColor: Colors.transparent,
                        isScrollControlled: true, // Evitar overflow
                        builder: (sheetContext) => SingleChildScrollView(
                          child: DrawingSheet(
                            controller: controller,
                            onClose: () => Navigator.of(sheetContext).pop(),
                          ),
                        ),
                      ).then((_) {
                        sheetClosed = true;
                      });
                    },
                    child: const Text('Abrir Sheet'),
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Act — Abrir o bottom sheet
      await tester.tap(find.text('Abrir Sheet'));
      await tester.pumpAndSettle();

      // Verificar que o sheet está aberto
      expect(find.text('Polígono'), findsOneWidget);
      expect(sheetClosed, isFalse);

      // Act — Tocar na ferramenta
      await tester.tap(find.text('Polígono'));
      await tester.pumpAndSettle();

      // Assert — Sheet fecha e controller permanece armed
      expect(sheetClosed, isTrue);
      expect(find.text('Polígono'), findsNothing);
      expect(controller.currentState, equals(DrawingState.armed));
      expect(controller.currentTool, equals(DrawingTool.polygon));

      controller.dispose();
    });

    testWidgets('📝 InstructionText deve atualizar no Tooltip', (
      WidgetTester tester,
    ) async {
      // Arrange
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Estado inicial
      expect(
        controller.instructionText,
        equals('Selecione uma ferramenta ou toque no mapa'),
      );

      // Act — Selecionar ferramenta
      await tester.tap(find.text('Polígono'));
      await tester.pump();

      // Assert
      expect(
        controller.instructionText,
        equals('Toque no mapa para iniciar o polígono'),
      );

      controller.dispose();
    });

    testWidgets('🔄 Trocar ferramenta deve atualizar estado visualmente', (
      WidgetTester tester,
    ) async {
      // Arrange
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Act — Selecionar primeira ferramenta
      await tester.tap(find.text('Polígono'));
      await tester.pump();
      expect(controller.currentTool, equals(DrawingTool.polygon));

      // Act — Selecionar segunda ferramenta (sem reabrir sheet para este teste)
      controller.selectTool('rectangle');
      await tester.pump();

      // Assert
      expect(controller.currentTool, equals(DrawingTool.rectangle));
      expect(controller.currentState, equals(DrawingState.armed));

      controller.dispose();
    });

    testWidgets('📊 Métricas devem aparecer quando há geometria', (
      WidgetTester tester,
    ) async {
      // Arrange
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Estado inicial — sem métricas
      expect(find.text('MÉTRICAS'), findsNothing);

      // Simular pontos no controller
      controller.selectTool('polygon');
      controller.appendDrawingPoint(const LatLng(-15.7801, -47.9292));
      controller.appendDrawingPoint(const LatLng(-15.7802, -47.9293));
      controller.appendDrawingPoint(const LatLng(-15.7803, -47.9291));
      controller.appendDrawingPoint(const LatLng(-15.7801, -47.9292));

      await tester.pumpAndSettle();

      // Assert — Métricas devem aparecer
      expect(find.text('MÉTRICAS'), findsOneWidget);
      expect(
        find.textContaining('ha'),
        findsWidgets,
      ); // Deve ter área em hectares

      controller.dispose();
    });

    testWidgets('💾 Revisão expõe CTA de salvar de forma explícita', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      controller.selectTool('polygon');
      controller.appendDrawingPoint(const LatLng(-15.7801, -47.9292));
      controller.appendDrawingPoint(const LatLng(-15.7802, -47.9293));
      controller.appendDrawingPoint(const LatLng(-15.7803, -47.9291));
      controller.completeDrawing();

      await tester.pumpAndSettle();

      expect(controller.currentState, DrawingState.reviewing);
      // Um único Salvar e título contextual (sem repetir "Ferramentas de Desenho").
      expect(find.text('Salvar talhão'), findsOneWidget);
      expect(
        find.byKey(const Key('drawing_review_save_cta_top')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('drawing_review_save_cta_bottom')),
        findsOneWidget,
      );

      controller.dispose();
    });

    testWidgets('✏️ Edição salva, limpa seleção e fecha o fluxo', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = MockDrawingRepository();
      final controller = DrawingController(repository: repository);
      var closeCount = 0;

      final feature = DrawingFeature(
        id: 'field-edit',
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
          nome: 'Talhão Editável',
          tipo: DrawingType.talhao,
          origem: DrawingOrigin.desenho_manual,
          status: DrawingStatus.rascunho,
          autorId: 'user-1',
          autorTipo: AuthorType.consultor,
          areaHa: 1,
          versao: 1,
          ativo: true,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
          syncStatus: SyncStatus.synced,
        ),
      );

      repository.savedFeatures.add(feature);
      await controller.loadFeatures();
      controller.selectFeature(controller.features.single);
      controller.startEditMode();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(
                  controller: controller,
                  onClose: () => closeCount++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.currentState, DrawingState.editing);
      expect(find.byKey(const Key('drawing_edit_save_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('drawing_edit_save_button')));
      await tester.pumpAndSettle();

      expect(controller.currentState, DrawingState.idle);
      expect(controller.selectedFeature, isNull);
      expect(closeCount, 1);

      controller.dispose();
    });

    testWidgets('💾 Salvar revisão dispara fechamento após persistir', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repository = MockDrawingRepository();
      final controller = DrawingController(repository: repository);
      var closeCount = 0;

      final container = ProviderContainer(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _FlowClientsRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(drawingClientProvider.notifier).loadClients();
      container
          .read(drawingClientProvider.notifier)
          .setClienteAtivo(
            'cli-flow',
            clientName: 'Cliente Fluxo',
            farmId: 'farm-flow',
            farmName: 'Fazenda Fluxo',
          );
      await container
          .read(drawingClientProvider.notifier)
          .loadFarms('cli-flow');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(
                  controller: controller,
                  onSaved: (_, {campoTestPhoto}) => closeCount++,
                ),
              ),
            ),
          ),
        ),
      );

      controller.selectTool('polygon');
      controller.appendDrawingPoint(const LatLng(-15.7801, -47.9292));
      controller.appendDrawingPoint(const LatLng(-15.7802, -47.9293));
      controller.appendDrawingPoint(const LatLng(-15.7803, -47.9291));
      controller.completeDrawing();

      await tester.pumpAndSettle();
      expect(controller.currentState, DrawingState.reviewing);

      await tester.tap(find.byKey(const Key('drawing_review_save_cta_bottom')));
      await tester.pumpAndSettle();

      expect(repository.savedFeatures, hasLength(1));
      expect(closeCount, 1);
      expect(controller.currentState, DrawingState.idle);

      controller.dispose();
    });

    testWidgets('↩️ Cancelar revisão fecha sheet e limpa operação', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = DrawingController(repository: MockDrawingRepository());
      var closeCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(
                  controller: controller,
                  onSaved: (_, {campoTestPhoto}) => closeCount++,
                ),
              ),
            ),
          ),
        ),
      );

      controller.selectTool('polygon');
      controller.appendDrawingPoint(const LatLng(-15.7801, -47.9292));
      controller.appendDrawingPoint(const LatLng(-15.7802, -47.9293));
      controller.appendDrawingPoint(const LatLng(-15.7803, -47.9291));
      controller.completeDrawing();

      await tester.pumpAndSettle();
      expect(controller.currentState, DrawingState.reviewing);

      final cancelButton = find.text('CANCELAR');
      await tester.ensureVisible(cancelButton);
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();

      expect(closeCount, 1);
      expect(controller.currentState, DrawingState.idle);

      controller.dispose();
    });
  });

  group('FIX-DRAW-FLOW-02 — Regressão Sheet State', () {
    testWidgets('🔁 Reabrir sheet após fechar deve funcionar', (
      WidgetTester tester,
    ) async {
      final controller = DrawingController(repository: MockDrawingRepository());
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorKey: navigatorKey,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        builder: (sheetContext) => SingleChildScrollView(
                          child: DrawingSheet(
                            controller: controller,
                            onClose: () => Navigator.of(sheetContext).pop(),
                          ),
                        ),
                      );
                    },
                    child: const Text('Abrir'),
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Abrir sheet
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Polígono'), findsOneWidget);

      // Selecionar ferramenta (sheet fecha automaticamente)
      await tester.tap(find.text('Polígono'));
      await tester.pumpAndSettle();
      expect(find.text('Polígono'), findsNothing);
      expect(controller.currentState, equals(DrawingState.armed));

      // Reabrir sheet
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Polígono'), findsOneWidget);

      controller.dispose();
    });

    testWidgets('🔁 Cancelar operação e reabrir sheet deve funcionar', (
      WidgetTester tester,
    ) async {
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Selecionar ferramenta via controller (evita hit test issues)
      controller.selectTool('polygon');
      await tester.pump();
      expect(controller.currentState, equals(DrawingState.armed));

      // Cancelar
      controller.cancelOperation();
      await tester.pump();
      expect(controller.currentState, equals(DrawingState.idle));

      // Reselecionar ferramenta
      controller.selectTool('freehand');
      await tester.pump();
      expect(controller.currentState, equals(DrawingState.armed));
      expect(controller.currentTool, equals(DrawingTool.freehand));

      controller.dispose();
    });

    testWidgets('🚫 Não deve lançar erro se controller for descartado', (
      WidgetTester tester,
    ) async {
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Descartar controller
      controller.dispose();

      // Tentar rebuild (não deve lançar erro)
      expect(() async {
        await tester.pump();
      }, returnsNormally);
    });
  });

  group('FIX-DRAW-FLOW-02 — Integration: Sheet + Controller', () {
    testWidgets(
      '🔗 Fluxo completo: abrir → selecionar → fechar → estado armed',
      (WidgetTester tester) async {
        final controller = DrawingController(
          repository: MockDrawingRepository(),
        );
        final navigatorKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              navigatorKey: navigatorKey,
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    return Column(
                      children: [
                        ElevatedButton(
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              builder: (sheetContext) => SingleChildScrollView(
                                child: DrawingSheet(
                                  controller: controller,
                                  onClose: () =>
                                      Navigator.of(sheetContext).pop(),
                                ),
                              ),
                            );
                          },
                          child: const Text('Desenhar'),
                        ),
                        // Simular indicador de estado
                        ListenableBuilder(
                          listenable: controller,
                          builder: (context, _) {
                            return Text(
                              'Estado: ${controller.currentState.name}',
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // 1. Estado inicial
        expect(find.text('Estado: idle'), findsOneWidget);

        // 2. Abrir sheet
        await tester.tap(find.text('Desenhar'));
        await tester.pumpAndSettle();
        expect(find.text('Polígono'), findsOneWidget);

        // 3. Selecionar ferramenta
        await tester.tap(find.text('Polígono'));
        await tester.pumpAndSettle();

        // 4. Sheet fecha ao selecionar; controller permanece armed
        expect(find.text('Polígono'), findsNothing);
        expect(find.text('Estado: armed'), findsOneWidget);
        expect(controller.currentTool, equals(DrawingTool.polygon));

        controller.dispose();
      },
    );

    testWidgets('🔗 Múltiplas ferramentas: trocar não deve quebrar', (
      WidgetTester tester,
    ) async {
      final controller = DrawingController(repository: MockDrawingRepository());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DrawingSheet(controller: controller),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Testar todas as ferramentas via controller (evita hit test issues em scroll)
      final tools = ['polygon', 'freehand', 'pivot'];

      for (final tool in tools) {
        controller.selectTool(tool);
        await tester.pump();
        expect(controller.currentState, equals(DrawingState.armed));
      }

      controller.dispose();
    });
  });
}
