import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_duplicate_stack_notice.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/services/drawing_feature_crud_service.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';

DrawingPolygon _square() => DrawingPolygon(
  coordinates: [
    [
      [0.0, 0.0],
      [0.01, 0.0],
      [0.01, 0.01],
      [0.0, 0.01],
      [0.0, 0.0],
    ],
  ],
);

class _CollapseTestRepository extends DrawingRepository {
  final List<DrawingFeature> saved = [];

  @override
  Future<List<DrawingFeature>> getAllFeatures() async => List.of(saved);

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {
    saved.removeWhere((f) => f.id == feature.id);
    saved.add(feature);
  }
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

  group('loadFeatures — sem tombstone por geometria igual', () {
    test('mantém duplicatas de mesmo nome e contorno ativas', () async {
      const crud = DrawingFeatureCrudService();
      final repo = _CollapseTestRepository();
      final a = crud.buildFeature(
        geometry: _square(),
        nome: 'Talhão 1',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'u',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      final b = crud.buildFeature(
        geometry: _square(),
        nome: 'Talhão 1',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'u',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      repo.saved.addAll([a, b]);

      String? notice;
      final controller = DrawingController(
        repository: repo,
        onDuplicateStackNotice: (message) => notice = message,
      );
      addTearDown(controller.dispose);

      await controller.loadFeatures();

      expect(controller.features, hasLength(2));
      expect(
        repo.saved.where((f) => !f.properties.ativo),
        isEmpty,
        reason: 'load não deve desativar duplicatas na pilha',
      );
      expect(notice, isNotNull);
      expect(buildDuplicateStackNotice(controller.features), isNotNull);
    });

    test('nomes diferentes na mesma geometria permanecem ativos', () async {
      const crud = DrawingFeatureCrudService();
      final repo = _CollapseTestRepository();
      repo.saved.addAll([
        crud.buildFeature(
          geometry: _square(),
          nome: 'Talhão 6',
          tipo: DrawingType.talhao,
          origem: DrawingOrigin.importacao_kml,
          autorId: 'u',
          autorTipo: AuthorType.consultor,
          clienteId: 'cli-1',
        ),
        crud.buildFeature(
          geometry: _square(),
          nome: 'Th 2',
          tipo: DrawingType.talhao,
          origem: DrawingOrigin.importacao_kml,
          autorId: 'u',
          autorTipo: AuthorType.consultor,
          clienteId: 'cli-1',
        ),
      ]);

      final controller = DrawingController(repository: repo);
      addTearDown(controller.dispose);
      await controller.loadFeatures();

      expect(controller.features, hasLength(2));
      expect(buildDuplicateStackNotice(controller.features), isNull);
    });
  });
}