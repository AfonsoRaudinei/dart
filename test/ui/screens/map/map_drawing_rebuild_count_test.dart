import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/core/contracts/i_agenda_session_bridge.dart';
import 'package:soloforte_app/core/contracts/i_agenda_session_bridge_provider.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_state.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/drawing/presentation/widgets/drawing_map_gesture_overlay.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/ui/components/map/map_sheet_state.dart';
import 'package:soloforte_app/ui/components/map/widgets/map_markers.dart';
import 'package:soloforte_app/ui/screens/map/widgets/map_build_orchestrator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeRepository extends DrawingRepository {
  @override
  Future<List<DrawingFeature>> getAllFeatures() async => [];

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<Set<String>> loadMaterializedSharedSourceClientIds() async => {};

  @override
  Future<void> saveFeature(DrawingFeature feature) async {}
}

class _FakeAgendaBridge implements IAgendaSessionBridge {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

const _counted = <String>[
  'MapCanvas',
  'FlutterMap',
  'DrawingMapGestureOverlay',
  '_MapControlsHost',
  'DrawingStateIndicator',
];

Map<String, int> _startCounting() {
  final counts = {for (final name in _counted) name: 0};
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    if (counts.containsKey(name)) counts[name] = counts[name]! + 1;
  };
  return counts;
}

void _stopCounting() => debugOnRebuildDirtyWidget = null;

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
  late MapController mapController;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpMap(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1800, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesService(
      await SharedPreferences.getInstance(),
    );
    controller = DrawingController(repository: _FakeRepository());
    mapController = MapController();
    final router = GoRouter(
      initialLocation: '/map',
      routes: [
        GoRoute(
          path: '/map',
          builder: (context, state) => Scaffold(
            body: MapBuildOrchestrator(
              mapController: mapController,
              setSheetState: (_, __) {},
              openOccurrenceSheet: (_, __) {},
              dropAreaVisitadaPin: (_, __) {},
              onAreaVisitada: () {},
              handleMapLongPress: (_, __) {},
              finishDrawing: () async {},
              toggleDrawMode: () {},
              centerOnUser: () {},
              onLocationModeChanged: (_) {},
              stopFollowing: () {},
              handleOccurrencePinTap: (_) {},
              applyInitialViewport: () {},
              downloadOfflineArea: () async {},
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          drawingControllerProvider.overrideWith((ref) => controller),
          preferencesServiceProvider.overrideWithValue(preferences),
          settingsRepositoryProvider.overrideWithValue(
            SettingsRepository(await SharedPreferences.getInstance()),
          ),
          agendaSessionBridgeProvider.overrideWithValue(_FakeAgendaBridge()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await settle(tester);
    tester.takeException();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
    tester.takeException();
  }

  MapOptions mapOptions(WidgetTester tester) =>
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options;

  Finder gestureListener() => find.descendant(
    of: find.byType(DrawingMapGestureOverlay),
    matching: find.byType(Listener),
  );

  testWidgets('métricas e vértices não reconstroem canvas nem overlay', (
    tester,
  ) async {
    await pumpMap(tester);
    final center = mapController.camera.center;
    LatLng at(int i) => LatLng(
      center.latitude + 0.001 * (i % 2),
      center.longitude + 0.0002 * i,
    );

    controller.selectTool('polygon');
    controller.appendDrawingPoint(at(0));
    controller.appendDrawingPoint(at(1));
    await settle(tester);

    final counts = _startCounting();
    for (var i = 2; i < 12; i++) {
      controller.appendDrawingPoint(at(i));
      await tester.pump(const Duration(milliseconds: 100));
    }
    _stopCounting();
    debugPrint('10 vértices: $counts');

    expect(controller.currentState, DrawingState.drawing);
    expect(controller.reviewPerimeterKm, greaterThan(0));
    expect(counts['_MapControlsHost'], greaterThan(0));
    expect(counts['MapCanvas'], 0);
    expect(counts['FlutterMap'], 0);
    expect(counts['DrawingMapGestureOverlay'], 0);
    await unmount(tester);
  });

  testWidgets('traço freehand não reconstrói canvas nem overlay', (
    tester,
  ) async {
    await pumpMap(tester);
    final center = mapController.camera.center;

    controller.selectTool('freehand');
    await settle(tester);
    expect(gestureListener(), findsWidgets);
    expect(
      mapOptions(tester).interactionOptions.flags & InteractiveFlag.drag,
      0,
      reason: 'freehand armado trava o arraste do mapa',
    );

    controller.beginFreehandStroke(center);
    await settle(tester);

    final counts = _startCounting();
    for (var i = 1; i <= 10; i++) {
      controller.extendFreehandStroke(
        LatLng(center.latitude + 0.0005 * i, center.longitude + 0.0005 * i * i),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    _stopCounting();
    debugPrint('10 pontos freehand: $counts');

    expect(counts['MapCanvas'], 0);
    expect(counts['FlutterMap'], 0);
    expect(counts['DrawingMapGestureOverlay'], 0);

    controller.cancelOperation();
    await settle(tester);
    expect(gestureListener(), findsNothing);
    expect(
      mapOptions(tester).interactionOptions.flags & InteractiveFlag.drag,
      isNot(0),
      reason: 'cancelar libera o arraste do mapa',
    );
    await unmount(tester);
  });

  testWidgets('overlay segue as etapas do pivô', (tester) async {
    await pumpMap(tester);
    final center = mapController.camera.center;
    final edge = LatLng(center.latitude + 0.002, center.longitude);

    controller.selectTool('pivot');
    await settle(tester);
    expect(gestureListener(), findsNothing);

    controller.handlePivotTap(center);
    await settle(tester);
    expect(gestureListener(), findsWidgets, reason: 'captura o raio');

    final counts = _startCounting();
    for (var i = 1; i <= 10; i++) {
      controller.updatePivotEdge(
        LatLng(center.latitude + 0.0002 * i, center.longitude),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    _stopCounting();
    debugPrint('10 ajustes de raio: $counts');
    expect(counts['MapCanvas'], 0);
    expect(counts['DrawingMapGestureOverlay'], 0);

    controller.finalizePivotEdge(edge);
    await settle(tester);
    expect(gestureListener(), findsNothing, reason: 'raio fechado, sem cruz');

    controller.handlePivotTap(center);
    await settle(tester);
    expect(controller.pivotAdjustUiVisible, isTrue);
    expect(gestureListener(), findsWidgets, reason: 'arraste do círculo');
    expect(
      mapOptions(tester).interactionOptions.flags & InteractiveFlag.drag,
      0,
    );
    await unmount(tester);
  });

  testWidgets('gestos continuam desenhando e movendo o pivô', (tester) async {
    await pumpMap(tester);
    final middle = tester.getCenter(find.byType(FlutterMap));

    controller.selectTool('freehand');
    await settle(tester);
    final stroke = await tester.startGesture(middle);
    for (var i = 1; i <= 6; i++) {
      await stroke.moveBy(Offset(i.isEven ? 30 : 5, 25));
      await tester.pump();
    }
    await stroke.up();
    await settle(tester);
    expect(controller.freehandPointCount, greaterThanOrEqualTo(3));
    expect(controller.isFreehandStrokeActive, isFalse);

    controller.cancelOperation();
    controller.selectTool('pivot');
    final center = mapController.camera.center;
    controller.handlePivotTap(center);
    await settle(tester);
    final radius = await tester.startGesture(middle + const Offset(40, 0));
    await radius.moveBy(const Offset(40, 0));
    await radius.up();
    await settle(tester);
    expect(controller.pivotRadiusFinalized, isTrue);

    controller.handlePivotTap(center);
    await settle(tester);
    final body = await tester.startGesture(middle + const Offset(20, 20));
    await tester.pump();
    expect(controller.isPivotHandleDragging, isTrue);
    await body.moveBy(const Offset(0, 40));
    await body.up();
    await settle(tester);
    expect(controller.isPivotHandleDragging, isFalse);
    expect(controller.pivotCenter, isNot(center));
    await unmount(tester);
  });

  testWidgets('indicador e toques do mapa seguem o estado do desenho', (
    tester,
  ) async {
    await pumpMap(tester);
    final context = tester.element(find.byType(MapBuildOrchestrator));
    final container = ProviderScope.containerOf(context, listen: false);
    final center = mapController.camera.center;
    bool markersAbsorbed() => tester
        .widget<AbsorbPointer>(
          find
              .ancestor(
                of: find.byType(MapMarkersWidget),
                matching: find.byType(AbsorbPointer),
              )
              .first,
        )
        .absorbing;

    expect(markersAbsorbed(), isFalse);
    controller.selectTool('polygon');
    await settle(tester);
    expect(find.text('Toque para iniciar desenho'), findsOneWidget);
    expect(markersAbsorbed(), isTrue);

    controller.appendDrawingPoint(center);
    controller.appendDrawingPoint(
      LatLng(center.latitude + 0.002, center.longitude),
    );
    controller.appendDrawingPoint(
      LatLng(center.latitude, center.longitude + 0.002),
    );
    await settle(tester);
    expect(find.text('Toque para iniciar desenho'), findsNothing);

    controller.completeDrawing();
    await settle(tester);
    expect(controller.currentState, DrawingState.reviewing);
    expect(find.text('Revisar e confirmar'), findsOneWidget);

    container.read(mapSheetStateProvider.notifier).state = const MapSheetState(
      type: MapSheetType.draw,
    );
    await settle(tester);
    expect(find.text('Revisar e confirmar'), findsNothing);
    await unmount(tester);
  });
}
