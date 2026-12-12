import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_state.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_utils.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';

const _outer = <List<double>>[
  [-47.93, -15.78],
  [-47.92, -15.78],
  [-47.92, -15.77],
  [-47.93, -15.77],
  [-47.93, -15.78],
];

class _HoleRepository extends DrawingRepository {
  _HoleRepository(this.features);

  final List<DrawingFeature> features;

  @override
  Future<List<DrawingFeature>> getAllFeatures() async => features;

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {}
}

DrawingFeature _brasiliaSquare() {
  final now = DateTime(2026, 10, 28);
  return DrawingFeature(
    id: 'talhao-bsb',
    geometry: DrawingPolygon(coordinates: [_outer]),
    properties: DrawingProperties(
      nome: 'Talhão BSB',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'user-1',
      autorTipo: AuthorType.consultor,
      areaHa: 100,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.synced,
    ),
  );
}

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

  setUp(() async {
    controller = DrawingController(
      repository: _HoleRepository([_brasiliaSquare()]),
    );
    await controller.loadFeatures();
    await Future<void>.delayed(Duration.zero);
  });

  tearDown(() {
    controller.dispose();
  });

  test('recorta o miolo e desconta a área no mesmo talhão', () async {
    expect(controller.features, isNotEmpty);
    controller.selectFeature(controller.features.first);
    final outerArea = DrawingUtils.calculateGeometryArea(
      DrawingPolygon(coordinates: [_outer]),
    );

    controller.startHoleCut();

    expect(controller.currentState, DrawingState.armed);
    expect(controller.isCuttingHole, isTrue);
    expect(controller.selectedFeature, isNotNull);
    expect(controller.currentTool, DrawingTool.polygon);
    expect(controller.liveAreaHa, closeTo(outerArea, 1e-6));
    expect(
      controller.instructionText,
      'Desenhe o contorno da parte que sai da área',
    );

    controller.appendDrawingPoint(const LatLng(-15.777, -47.927));
    controller.appendDrawingPoint(const LatLng(-15.777, -47.923));
    controller.appendDrawingPoint(const LatLng(-15.773, -47.925));

    expect(controller.currentState, DrawingState.drawing);
    expect(controller.liveAreaHa, lessThan(outerArea));
    expect(controller.liveAreaHa, greaterThan(0));

    controller.completeDrawing();

    expect(controller.currentState, DrawingState.selected);
    expect(controller.isCuttingHole, isFalse);
    final selected = controller.selectedFeature!;
    final geometry = selected.geometry as DrawingPolygon;
    expect(geometry.coordinates, hasLength(2));
    expect(selected.properties.areaHa, lessThan(outerArea));
    expect(selected.properties.areaHa, greaterThan(0));
  });

  test('cancelar no armed volta para o talhão selecionado', () async {
    controller.selectFeature(controller.features.first);
    final id = controller.selectedFeature!.id;

    controller.startHoleCut();
    expect(controller.currentState, DrawingState.armed);
    expect(controller.isCuttingHole, isTrue);

    controller.cancelOperation();

    expect(controller.currentState, DrawingState.selected);
    expect(controller.isCuttingHole, isFalse);
    expect(controller.selectedFeature?.id, id);
  });

  test('ponto fora do talhão não confirma e permanece em drawing', () async {
    controller.selectFeature(controller.features.first);
    final outerArea = DrawingUtils.calculateGeometryArea(
      DrawingPolygon(coordinates: [_outer]),
    );

    controller.startHoleCut();
    controller.appendDrawingPoint(const LatLng(-15.777, -47.927));
    controller.appendDrawingPoint(const LatLng(-15.777, -47.923));
    controller.appendDrawingPoint(const LatLng(-15.775, -47.90));

    expect(controller.currentState, DrawingState.drawing);
    controller.completeDrawing();

    expect(controller.currentState, DrawingState.drawing);
    expect(controller.isCuttingHole, isTrue);
    expect(
      controller.intersectionWarningMessage,
      'O recorte precisa ficar dentro do talhão.',
    );
    expect(controller.liveAreaHa, closeTo(outerArea, 1e-6));
    final geometry = controller.selectedFeature!.geometry as DrawingPolygon;
    expect(geometry.coordinates, hasLength(1));
  });

  test('Recortar durante edição aplica vértices pendentes e abre hole cut',
      () async {
    controller.selectFeature(controller.features.first);
    controller.startEditMode();
    expect(controller.currentState, DrawingState.editing);

    const moved = LatLng(-15.781, -47.931);
    controller.moveVertex(0, 0, moved);
    await controller.startHoleCutFromEdit();

    expect(controller.currentState, DrawingState.armed);
    expect(controller.isCuttingHole, isTrue);
    expect(controller.selectedFeature, isNotNull);
    final geometry = controller.selectedFeature!.geometry as DrawingPolygon;
    expect(geometry.coordinates.first[0][1], closeTo(moved.latitude, 1e-6));
    expect(geometry.coordinates.first[0][0], closeTo(moved.longitude, 1e-6));
  });

  test('remove hole → undo restores hole count and area', () async {
    controller.selectFeature(controller.features.first);
    controller.startHoleCut();
    controller.appendDrawingPoint(const LatLng(-15.777, -47.927));
    controller.appendDrawingPoint(const LatLng(-15.777, -47.923));
    controller.appendDrawingPoint(const LatLng(-15.773, -47.925));
    controller.completeDrawing();

    final outerArea = DrawingUtils.calculateGeometryArea(
      DrawingPolygon(coordinates: [_outer]),
    );
    final withHoleArea = DrawingUtils.calculateGeometryArea(
      controller.selectedFeature!.geometry,
    );

    controller.startEditMode();
    expect(controller.editHoleRingCount, 1);

    controller.removeSelectedHoleRing();
    expect(controller.editHoleRingCount, 0);
    expect(controller.canUndo, isTrue);

    controller.undoEdit();
    expect(controller.editHoleRingCount, 1);
    expect(
      DrawingUtils.calculateGeometryArea(controller.liveGeometry!),
      closeTo(withHoleArea, 1e-4),
    );
    expect(
      DrawingUtils.calculateGeometryArea(controller.liveGeometry!),
      lessThan(outerArea),
    );
  });

  test('two holes: remove one → undo restores both', () async {
    const holeA = <List<double>>[
      [-47.927, -15.777],
      [-47.923, -15.777],
      [-47.923, -15.773],
      [-47.927, -15.773],
      [-47.927, -15.777],
    ];
    const holeB = <List<double>>[
      [-47.929, -15.779],
      [-47.928, -15.779],
      [-47.928, -15.778],
      [-47.929, -15.778],
      [-47.929, -15.779],
    ];
    final twoHoles = DrawingFeature(
      id: 'talhao-two-holes',
      geometry: DrawingPolygon(coordinates: [_outer, holeA, holeB]),
      properties: _brasiliaSquare().properties,
    );
    controller.dispose();
    controller = DrawingController(
      repository: _HoleRepository([twoHoles]),
    );
    await controller.loadFeatures();
    await Future<void>.delayed(Duration.zero);

    controller.selectFeature(controller.features.first);
    controller.startEditMode();
    expect(controller.editHoleRingCount, 2);

    controller.selectEditVertex(1, 0);
    controller.removeSelectedHoleRing();
    expect(controller.editHoleRingCount, 1);
    expect(controller.canUndo, isTrue);

    controller.undoEdit();
    expect(controller.editHoleRingCount, 2);
  });

  test('sketch polígono novo inicia recorte e cancelamento restaura vértices', () {
    controller.selectTool('polygon');
    controller.appendDrawingPoint(const LatLng(-15.78, -47.93));
    controller.appendDrawingPoint(const LatLng(-15.78, -47.92));
    controller.appendDrawingPoint(const LatLng(-15.77, -47.92));
    expect(controller.canStartHoleCutFromSketch, isTrue);
    final pointCount = controller.currentPoints.length;

    controller.startHoleCutFromDrawing();
    expect(controller.currentState, DrawingState.armed);
    expect(controller.isCuttingHole, isTrue);
    expect(controller.holeCutFeatureId, kSketchHoleCutFeatureId);

    controller.cancelOperation();
    expect(controller.isCuttingHole, isFalse);
    expect(controller.currentPoints.length, pointCount);
  });

  test('confirmar furo em sketch deixa geometria composta em memória', () {
    controller.selectTool('polygon');
    controller.appendDrawingPoint(const LatLng(-15.78, -47.93));
    controller.appendDrawingPoint(const LatLng(-15.78, -47.92));
    controller.appendDrawingPoint(const LatLng(-15.77, -47.92));
    controller.appendDrawingPoint(const LatLng(-15.77, -47.93));
    controller.startHoleCutFromDrawing();
    controller.appendDrawingPoint(const LatLng(-15.777, -47.927));
    controller.appendDrawingPoint(const LatLng(-15.777, -47.923));
    controller.appendDrawingPoint(const LatLng(-15.773, -47.925));
    controller.completeDrawing();

    expect(controller.isCuttingHole, isFalse);
    expect(controller.currentState, DrawingState.reviewing);
    final geom = controller.liveGeometry;
    expect(geom, isA<DrawingPolygon>());
    expect((geom! as DrawingPolygon).coordinates.length, 2);
  });

  test('excluir recorte interno na edição restaura área externa', () async {
    controller.selectFeature(controller.features.first);
    controller.startHoleCut();
    controller.appendDrawingPoint(const LatLng(-15.777, -47.927));
    controller.appendDrawingPoint(const LatLng(-15.777, -47.923));
    controller.appendDrawingPoint(const LatLng(-15.773, -47.925));
    controller.completeDrawing();

    final outerArea = DrawingUtils.calculateGeometryArea(
      DrawingPolygon(coordinates: [_outer]),
    );
    final withHoleArea = DrawingUtils.calculateGeometryArea(
      controller.selectedFeature!.geometry,
    );
    expect(withHoleArea, lessThan(outerArea));

    controller.startEditMode();
    expect(controller.editHoleRingCount, 1);
    expect(controller.canRemoveHoleRing, isTrue);

    controller.removeSelectedHoleRing();

    expect(controller.editHoleRingCount, 0);
    expect(
      DrawingUtils.calculateGeometryArea(controller.liveGeometry!),
      closeTo(outerArea, 1e-4),
    );
  });
}
