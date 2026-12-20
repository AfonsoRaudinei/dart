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
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_client_provider.dart';
import 'package:soloforte_app/modules/drawing/presentation/widgets/drawing_sheet.dart';

class _MockDrawingRepository extends DrawingRepository {
  @override
  Future<List<DrawingFeature>> getAllFeatures() async => [];

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];
}

class _ClientsRepository implements IClientsRepository {
  @override
  Future<List<Client>> getClients() async => const [
    Client(id: 'c1', name: 'Gustavo lang'),
    Client(id: 'c2', name: 'José Augusto miranda'),
  ];

  @override
  Future<List<Farm>> getFarms(String clientId) async {
    if (clientId == 'c1') {
      return const [
        Farm(
          id: 'f1',
          clientId: 'c1',
          name: 'Fazenda Gustavo',
          city: '',
          state: '',
        ),
      ];
    }
    return const [
      Farm(id: 'f2', clientId: 'c2', name: 'Fazenda José', city: '', state: ''),
    ];
  }

  @override
  Future<void> saveFarm(Farm farm, String clientId) async {}
}

Widget _harness(DrawingController controller) {
  return ProviderScope(
    overrides: [
      drawingClientsRepositoryProvider.overrideWithValue(_ClientsRepository()),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 2000,
          child: DrawingSheet(
            controller: controller,
            onClose: () {},
            onSaved: (_, {campoTestPhoto}) {},
          ),
        ),
      ),
    ),
  );
}

Future<void> _pickClient(WidgetTester tester, String query, String name) async {
  final search = find.widgetWithText(TextField, 'Buscar cliente');
  await tester.enterText(search, query);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

ElevatedButton _saveButton(WidgetTester tester) =>
    tester.widget<ElevatedButton>(
      find.byKey(const Key('drawing_review_save_cta_bottom')),
    );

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

  late DrawingController controller;

  setUp(() {
    controller = DrawingController(repository: _MockDrawingRepository());
    controller.selectTool('polygon');
    controller.appendDrawingPoint(const LatLng(-15.0, -47.0));
    controller.appendDrawingPoint(const LatLng(-15.001, -47.0));
    controller.appendDrawingPoint(const LatLng(-15.001, -47.001));
    controller.completeDrawing();
  });

  tearDown(() => controller.dispose());

  testWidgets(
    'trocar de cliente limpa a fazenda e lista só as do novo cliente',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_harness(controller));
      await tester.pumpAndSettle();

      await _pickClient(tester, 'jos', 'José Augusto miranda');
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar fazenda / grupo'),
        'faz',
      );
      await tester.pumpAndSettle();
      expect(find.text('Fazenda José'), findsOneWidget);
      await tester.tap(find.text('Fazenda José'));
      await tester.pumpAndSettle();

      // Limpa o cliente (x) e escolhe outro.
      await tester.tap(find.byTooltip('Limpar').first);
      await tester.pumpAndSettle();
      await _pickClient(tester, 'gus', 'Gustavo lang');

      expect(find.text('Fazenda José'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar fazenda / grupo'),
        'faz',
      );
      await tester.pumpAndSettle();
      expect(find.text('Fazenda Gustavo'), findsOneWidget);
      expect(find.text('Fazenda José'), findsNothing);
      expect(find.text('Nova Fazenda'), findsOneWidget);
    },
  );

  testWidgets('SALVAR só habilita com cliente + fazenda + nome', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_harness(controller));
    await tester.pumpAndSettle();
    expect(_saveButton(tester).onPressed, isNull);

    await _pickClient(tester, 'gus', 'Gustavo lang');
    expect(_saveButton(tester).onPressed, isNull, reason: 'sem fazenda');

    await tester.enterText(
      find.widgetWithText(TextField, 'Buscar fazenda / grupo'),
      'faz',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fazenda Gustavo'));
    await tester.pumpAndSettle();
    expect(_saveButton(tester).onPressed, isNotNull);

    await tester.enterText(find.byType(TextFormField).first, '  ');
    await tester.pumpAndSettle();
    expect(_saveButton(tester).onPressed, isNull, reason: 'sem nome');
  });

  testWidgets(
    'cliente map-first sem fazenda habilita busca de fazenda e exibe dica',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          drawingClientsRepositoryProvider.overrideWithValue(
            _ClientsRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(drawingClientProvider.notifier).setClienteAtivo(
            'c1',
            clientName: 'Gustavo lang',
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: Scaffold(body: _harness(controller))),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Gustavo lang'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Buscar fazenda / grupo'),
        findsOneWidget,
      );
      expect(_saveButton(tester).onPressed, isNull);

      expect(
        find.text('Escolha uma fazenda ou grupo para liberar o Salvar.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Buscar fazenda / grupo'),
        'faz',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fazenda Gustavo'));
      await tester.pumpAndSettle();

      expect(_saveButton(tester).onPressed, isNotNull);
      expect(
        find.text('Escolha uma fazenda ou grupo para liberar o Salvar.'),
        findsNothing,
      );
    },
  );

  testWidgets('SALVAR habilita com fazenda só na pré-seleção do mapa', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        drawingClientsRepositoryProvider.overrideWithValue(
          _ClientsRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(drawingClientProvider.notifier).setClienteAtivo(
          'c1',
          clientName: 'Gustavo lang',
          farmId: 'f1',
          farmName: 'Fazenda Gustavo',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: _harness(controller))),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(_saveButton(tester).onPressed, isNotNull);
  });
}
