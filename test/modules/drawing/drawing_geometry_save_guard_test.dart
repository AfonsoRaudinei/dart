import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/services/drawing_feature_crud_service.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';

DrawingPolygon _square({double offset = 0}) => DrawingPolygon(
  coordinates: [
    [
      [offset, offset],
      [0.01 + offset, offset],
      [0.01 + offset, 0.01 + offset],
      [offset, 0.01 + offset],
      [offset, offset],
    ],
  ],
);

class _GuardTestRepository extends DrawingRepository {
  final savedFeatures = <DrawingFeature>[];

  @override
  Future<List<DrawingFeature>> getAllFeatures() async =>
      List.of(savedFeatures);

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {
    savedFeatures.removeWhere((f) => f.id == feature.id);
    savedFeatures.add(feature);
  }

  @override
  Future<double> getTotalAreaByClienteId(String clienteId) async => 0;

  @override
  Future<void> updateClientAreaTotal(String clientId, double areaTotal) async {}
}

Future<(DrawingController, _GuardTestRepository)> _controller() async {
  final repository = _GuardTestRepository();
  final controller = DrawingController(repository: repository);
  await controller.loadFeatures();
  return (controller, repository);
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

  group('DrawingController — geometry save guard', () {
    test('addFeature não persiste contorno duplicado — redireciona', () async {
      final (controller, repo) = await _controller();

      final first = await controller.addFeature(
        geometry: _square(),
        nome: 'Talhão 6',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      expect(first, isNotNull);
      expect(repo.savedFeatures, hasLength(1));

      final second = await controller.addFeature(
        geometry: _square(),
        nome: 'Th 2',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );

      expect(second?.id, equals(first!.id));
      expect(repo.savedFeatures, hasLength(1));
      expect(controller.takeDuplicateContourNotice(), isNotNull);
      expect(controller.errorMessage, isNull);
      expect(controller.features, hasLength(1));
    });

    test('desenho manual idêntico redireciona sem erro de sobreposição', () async {
      final (controller, repo) = await _controller();

      await controller.addFeature(
        geometry: _square(),
        nome: 'Talhão A',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );

      final redirected = await controller.addFeature(
        geometry: _square(),
        nome: 'Talhão B',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );

      expect(redirected, isNotNull);
      expect(repo.savedFeatures, hasLength(1));
      expect(controller.errorMessage, isNull);
      expect(controller.takeDuplicateContourNotice(), isNotNull);
    });

    test('addFeaturesFromGeometry pula partes já existentes', () async {
      final (controller, repo) = await _controller();

      await controller.addFeature(
        geometry: _square(),
        nome: 'Talhão 1',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      expect(repo.savedFeatures, hasLength(1));

      final multi = DrawingMultiPolygon(
        coordinates: [
          _square().coordinates,
          _square(offset: 0.02).coordinates,
        ],
      );

      final created = await controller.addFeaturesFromGeometry(
        geometry: multi,
        nome: 'Import',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );

      expect(created, hasLength(1));
      expect(repo.savedFeatures, hasLength(2));
      final skipped = controller.takeImportSkippedDuplicateLabels();
      expect(skipped, contains('Import 1'));
    });

    test('duplicateSelectedFeatures ainda cria cópia deslocada', () async {
      final repository = _GuardTestRepository();
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);

      final seed = const DrawingFeatureCrudService().buildFeature(
        geometry: _square(),
        nome: 'Original',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      repository.savedFeatures.add(seed);
      await controller.loadFeatures();

      controller.setMultiSelectEnabled(true);
      controller.toggleFeatureSelection(seed);

      await controller.duplicateSelectedFeatures();

      expect(controller.selectedFeatures, isNotEmpty);
      expect(controller.features, hasLength(2));
      expect(repository.savedFeatures, hasLength(2));
    });
  });
}