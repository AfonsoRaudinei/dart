import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/feature_flags/feature_flag_model.dart';
import 'package:soloforte_app/core/feature_flags/feature_flag_providers.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_state.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_feature_actions_mode.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/modules/drawing/domain/repositories/i_clients_repository.dart';
import 'package:soloforte_app/modules/drawing/infra/clients/i_clients_repository_provider.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';
import 'package:soloforte_app/ui/components/map/map_bottom_sheet.dart';
import 'package:soloforte_app/ui/components/map/map_sheet_state.dart';

import '../../../support/bounded_pump.dart';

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

  testWidgets('selecionar poligono e sair da selecao limpa destaque e fecha', (
    tester,
  ) async {
    final controller = await _createController();
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    controller.selectFeature(
      controller.features.single,
      actionsMode: DrawingFeatureActionsMode.full,
    );

    await _pumpHost(tester, hostKey, controller);

    expect(find.byType(MapBottomSheet), findsOneWidget);
    expect(
      find.byKey(const Key('drawing_selected_exit_button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('drawing_selected_exit_button')));
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.selectedFeature, isNull);
    expect(controller.currentState, DrawingState.idle);
  });

  testWidgets('selecionar e fechar no X remove destaque ativo', (tester) async {
    final controller = await _createController();
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    controller.selectFeature(
      controller.features.single,
      actionsMode: DrawingFeatureActionsMode.full,
    );

    await _pumpHost(tester, hostKey, controller);

    await tester.tap(find.byKey(const Key('drawing_sheet_close')));
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.selectedFeature, isNull);
    expect(controller.currentState, DrawingState.idle);
  });

  testWidgets('selecionar e fechar por gesto remove destaque ativo', (
    tester,
  ) async {
    final controller = await _createController();
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    controller.selectFeature(
      controller.features.single,
      actionsMode: DrawingFeatureActionsMode.full,
    );

    await _pumpHost(tester, hostKey, controller);

    final rootRect = tester.getRect(
      find.byKey(const Key('map_bottom_sheet_root')),
    );
    final dragStart = Offset(rootRect.center.dx, rootRect.top + 24);

    await tester.flingFrom(dragStart, const Offset(0, 700), 1800);
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.selectedFeature, isNull);
    expect(controller.currentState, DrawingState.idle);
  });

  testWidgets('editar fecha o sheet e saveEdit persiste geometria', (
    tester,
  ) async {
    final repository = _HostDrawingRepository(_feature());
    final controller = await _createController(repository: repository);
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    controller.selectFeature(
      controller.features.single,
      actionsMode: DrawingFeatureActionsMode.full,
    );

    await _pumpHost(tester, hostKey, controller);

    await tester.tap(find.byKey(const Key('drawing_selected_edit_button')));
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.currentState, DrawingState.editing);

    controller.moveVertex(0, 0, const LatLng(-9.995, -47.995));
    await pumpSettleBounded(tester);

    expect(await controller.saveEdit(), isTrue);
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.currentState, DrawingState.selected);
    expect(controller.selectedFeature, isNotNull);
    expect(repository.saved, isNotEmpty);

    final saved = repository.saved.last.geometry as DrawingPolygon;
    expect(saved.coordinates.first.first, equals(const [-47.995, -9.995]));
  });

  testWidgets('editar fecha o sheet e cancelEdit preserva geometria original', (
    tester,
  ) async {
    final repository = _HostDrawingRepository(_feature());
    final controller = await _createController(repository: repository);
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    controller.selectFeature(
      controller.features.single,
      actionsMode: DrawingFeatureActionsMode.full,
    );
    final original = (controller.selectedFeature!.geometry as DrawingPolygon)
        .coordinates
        .first
        .first;

    await _pumpHost(tester, hostKey, controller);

    await tester.tap(find.byKey(const Key('drawing_selected_edit_button')));
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.currentState, DrawingState.editing);

    controller.moveVertex(0, 0, const LatLng(-9.995, -47.995));
    await pumpSettleBounded(tester);

    controller.cancelEdit();
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.currentState, DrawingState.selected);
    expect(controller.selectedFeature, isNotNull);
    expect(repository.saved, isEmpty);

    final current = (controller.selectedFeature!.geometry as DrawingPolygon)
        .coordinates
        .first
        .first;
    expect(current, equals(original));
  });

  testWidgets('1A: editar geometria fecha chrome e preserva editing', (
    tester,
  ) async {
    final controller = await _createController();
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    controller.selectFeature(
      controller.features.single,
      actionsMode: DrawingFeatureActionsMode.full,
    );

    await _pumpHost(tester, hostKey, controller);

    await tester.tap(find.byKey(const Key('drawing_selected_edit_button')));
    await pumpSettleBounded(tester);

    controller.moveVertex(0, 0, const LatLng(-9.995, -47.995));
    await pumpSettleBounded(tester);

    expect(find.text('Descartar alterações?'), findsNothing);
    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.currentState, DrawingState.editing);
    expect(controller.hasPendingEditChanges, isTrue);
  });

  testWidgets('tap Polígono fecha sheet e preserva ferramenta armed', (
    tester,
  ) async {
    final controller = await _createController();
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    expect(controller.currentState, DrawingState.idle);

    await _pumpHost(tester, hostKey, controller);

    expect(find.text('Polígono'), findsOneWidget);

    await tester.tap(find.text('Polígono'));
    await pumpSettleBounded(tester);

    expect(find.byType(MapBottomSheet), findsNothing);
    expect(hostKey.currentState!.closeCount, 1);
    expect(controller.currentState, DrawingState.armed);
    expect(controller.currentTool, DrawingTool.polygon);
  });

  testWidgets(
    'nao exibe fallback indisponivel quando flag drawing_v1 esta desabilitada',
    (tester) async {
      final controller = await _createController();
      addTearDown(controller.dispose);

      await _pumpHost(
        tester,
        GlobalKey<_MapBottomSheetHostState>(),
        controller,
        flag: FeatureFlag.disabled('drawing_v1'),
      );

      expect(find.text('Funcionalidade Indisponível'), findsNothing);
      expect(find.text('Polígono'), findsOneWidget);
    },
  );

  testWidgets('abrir e fechar repetidamente nao deixa selecao residual', (
    tester,
  ) async {
    final controller = await _createController();
    final hostKey = GlobalKey<_MapBottomSheetHostState>();
    addTearDown(controller.dispose);

    await _pumpHost(tester, hostKey, controller);

    for (var i = 0; i < 3; i++) {
      controller.selectFeature(
        controller.features.single,
        actionsMode: DrawingFeatureActionsMode.full,
      );
      hostKey.currentState!.show();
      await pumpSettleBounded(tester);

      expect(find.byType(MapBottomSheet), findsOneWidget);
      expect(controller.selectedFeature, isNotNull);

      await tester.tap(find.byKey(const Key('drawing_sheet_close')));
      await pumpSettleBounded(tester);

      expect(find.byType(MapBottomSheet), findsNothing);
      expect(controller.selectedFeature, isNull);
      expect(controller.currentState, DrawingState.idle);
    }

    expect(hostKey.currentState!.closeCount, 3);
  });

  testWidgets('teclado levanta o host acima da área do teclado', (
    tester,
  ) async {
    final controller = await _createController();
    addTearDown(controller.dispose);

    await _pumpHost(tester, GlobalKey<_MapBottomSheetHostState>(), controller);

    const keyboardLogical = 300.0;
    tester.view.viewInsets = FakeViewPadding(
      bottom: keyboardLogical * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final screenHeight = tester.getSize(find.byType(Scaffold)).height;
    final sheetRect = tester.getRect(
      find.byKey(const Key('map_bottom_sheet_root')),
    );
    expect(
      sheetRect.bottom,
      lessThanOrEqualTo(screenHeight - keyboardLogical + 0.5),
    );
    expect(find.byType(AnimatedPadding), findsNothing);
  });
}

Future<void> _pumpHost(
  WidgetTester tester,
  GlobalKey<_MapBottomSheetHostState> hostKey,
  DrawingController controller, {
  FeatureFlag flag = const FeatureFlag(
    key: 'drawing_v1',
    enabled: true,
    rolloutPercentage: 100,
    version: 1,
  ),
}) async {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        drawingFlagProvider.overrideWith((ref) async => flag),
        currentUserRoleProvider.overrideWithValue(UserRole.consultor),
        drawingClientsRepositoryProvider.overrideWithValue(
          _HostClientsRepository(),
        ),
      ],
      child: MaterialApp(
        home: _MapBottomSheetHost(key: hostKey, controller: controller),
      ),
    ),
  );
  await pumpUiFrames(tester);
}

Future<DrawingController> _createController({
  _HostDrawingRepository? repository,
}) async {
  final controller = DrawingController(
    repository: repository ?? _HostDrawingRepository(_feature()),
  );
  await controller.loadFeatures();
  return controller;
}

class _MapBottomSheetHost extends StatefulWidget {
  const _MapBottomSheetHost({super.key, required this.controller});

  final DrawingController controller;

  @override
  State<_MapBottomSheetHost> createState() => _MapBottomSheetHostState();
}

class _MapBottomSheetHostState extends State<_MapBottomSheetHost> {
  bool _isVisible = true;
  var closeCount = 0;
  MapSheetState _state = const MapSheetState(type: MapSheetType.draw);

  void show() {
    setState(() => _isVisible = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(child: Container(color: Colors.black12)),
          if (_isVisible)
            Align(
              alignment: Alignment.bottomCenter,
              child: MapBottomSheet(
                drawingController: widget.controller,
                onLocationRequested: () {},
                onClose: () {
                  setState(() {
                    closeCount++;
                    _isVisible = false;
                  });
                },
                state: _state,
                onStateChange: (newState) {
                  setState(() => _state = newState);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _HostClientsRepository implements IClientsRepository {
  @override
  Future<List<Client>> getClients() async => const [];

  @override
  Future<List<Farm>> getFarms(String clientId) async => const [];

  @override
  Future<void> saveFarm(Farm farm, String clientId) async {}
}

class _HostDrawingRepository extends DrawingRepository {
  _HostDrawingRepository(this.initial);

  final DrawingFeature initial;
  final List<DrawingFeature> saved = [];

  @override
  Future<List<DrawingFeature>> getAllFeatures() async => [initial];

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {
    saved.add(feature);
  }
}

DrawingFeature _feature() {
  final now = DateTime(2026);
  return DrawingFeature(
    id: 'field-host-1',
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
      nome: 'Talhão Host',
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
      syncStatus: SyncStatus.synced,
    ),
  );
}
