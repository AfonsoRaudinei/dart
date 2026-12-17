import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';

/// Camada 4 — enforcement da guarda save-time (Camada 2).
///
/// CI: `arch_check` exige este arquivo (REGRA-AGENTE-DRAWINGS-1).

DrawingPolygon _kmlSquare() => DrawingPolygon(
  coordinates: [
    [
      [-47.0, -15.0],
      [-46.99, -15.0],
      [-46.99, -14.99],
      [-47.0, -14.99],
      [-47.0, -15.0],
    ],
  ],
);

class _EnforcementRepository extends DrawingRepository {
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

int _activePersistedCount(_EnforcementRepository repo) => repo.savedFeatures
    .where((feature) => feature.properties.ativo)
    .length;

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

  group('Camada 4 — duplicate save enforcement', () {
    test('segundo save com a mesma geometria não aumenta a contagem', () async {
      final repo = _EnforcementRepository();
      final controller = DrawingController(repository: repo);
      addTearDown(controller.dispose);
      await controller.loadFeatures();

      await controller.addFeature(
        geometry: _kmlSquare(),
        nome: 'Primeiro',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-kml',
      );
      expect(_activePersistedCount(repo), 1);
      expect(controller.features, hasLength(1));

      await controller.addFeature(
        geometry: _kmlSquare(),
        nome: 'Segundo nome',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-kml',
      );

      expect(_activePersistedCount(repo), 1);
      expect(controller.features, hasLength(1));
    });

    test('importação repetida do mesmo KML não cria segundo ativo', () async {
      final repo = _EnforcementRepository();
      final controller = DrawingController(repository: repo);
      addTearDown(controller.dispose);
      await controller.loadFeatures();

      final geometry = _kmlSquare();
      const baseArgs = (
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'user-1',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-kml',
      );

      final firstRun = await controller.addFeaturesFromGeometry(
        geometry: geometry,
        nome: 'Talhão KML',
        tipo: baseArgs.tipo,
        origem: baseArgs.origem,
        autorId: baseArgs.autorId,
        autorTipo: baseArgs.autorTipo,
        clienteId: baseArgs.clienteId,
      );
      expect(firstRun, hasLength(1));
      expect(_activePersistedCount(repo), 1);

      final secondRun = await controller.addFeaturesFromGeometry(
        geometry: geometry,
        nome: 'Talhão KML (reimport)',
        tipo: baseArgs.tipo,
        origem: baseArgs.origem,
        autorId: baseArgs.autorId,
        autorTipo: baseArgs.autorTipo,
        clienteId: baseArgs.clienteId,
      );

      expect(secondRun, hasLength(1));
      expect(secondRun.first.id, equals(firstRun.first.id));
      expect(_activePersistedCount(repo), 1);
      expect(controller.features, hasLength(1));
    });
  });
}