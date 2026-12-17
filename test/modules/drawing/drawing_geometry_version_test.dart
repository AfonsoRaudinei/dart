import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/controllers/drawing_controller.dart';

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

  test('soltar vértice não cria outra versão ativa', () async {
    final original = _feature(id: 'talhao-a');
    final repository = _MemoryDrawingRepository([original]);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();

    controller.selectFeature(controller.features.single);
    controller.startEditMode();
    controller.updateVertexPosition(0, 0, const LatLng(0.02, -0.02));

    expect(controller.features, hasLength(1));
    expect(controller.features.single.id, 'talhao-a');
    expect(repository.active.map((feature) => feature.id), ['talhao-a']);
  });

  test('dois saveEdit seguidos deixam uma versão ativa', () async {
    final original = _feature(id: 'talhao-a');
    final repository = _MemoryDrawingRepository([
      original,
    ], delay: const Duration(milliseconds: 30));
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();

    controller.selectFeature(controller.features.single);
    controller.startEditMode();
    controller.updateVertexPosition(0, 1, const LatLng(0.03, -0.01));

    final first = controller.saveEdit();
    final second = controller.saveEdit();
    await Future.wait([first, second]);

    expect(repository.active, hasLength(1));
    expect(repository.active.single.id, isNot('talhao-a'));
    expect(
      repository.rows
          .singleWhere((feature) => feature.id == 'talhao-a')
          .properties
          .ativo,
      isFalse,
    );
    expect(controller.features, hasLength(1));
  });

  test('carga desativa a versão antiga da mesma cadeia', () async {
    final older = _feature(id: 'talhao-antigo', areaHa: 519.627);
    final newer = _feature(
      id: 'talhao-novo',
      areaHa: 236.610,
      versao: 2,
      versaoAnteriorId: 'talhao-antigo',
    );
    final repository = _MemoryDrawingRepository([older, newer]);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);

    await controller.loadFeatures();

    expect(controller.features.map((feature) => feature.id), ['talhao-novo']);
    expect(
      repository.rows
          .singleWhere((feature) => feature.id == 'talhao-antigo')
          .properties
          .ativo,
      isFalse,
    );
    expect(repository.active.single.id, 'talhao-novo');
  });

  test(
    'editar talhão sincronizado deixa a versão anterior pending_sync',
    () async {
      final original = _feature(id: 'talhao-a', syncStatus: SyncStatus.synced);
      final repository = _MemoryDrawingRepository([original]);
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      await _drainLoads();

      controller.selectFeature(controller.features.single);
      controller.startEditMode();
      controller.updateVertexPosition(0, 1, const LatLng(0.03, -0.01));
      await controller.saveEdit();

      final previous = repository.rows.singleWhere(
        (feature) => feature.id == 'talhao-a',
      );
      expect(previous.properties.ativo, isFalse);
      expect(previous.properties.syncStatus, SyncStatus.pending_sync);
      expect(previous.properties.updatedAt.isAfter(DateTime(2026)), isTrue);
      expect(controller.features, hasLength(1));
      expect(controller.features.single.id, isNot('talhao-a'));
    },
  );

  test(
    'carga esconde geometria idêntica mais antiga do mesmo cliente',
    () async {
      final older = _feature(
        id: 'talhao-velho',
        clienteId: 'cliente-1',
        syncStatus: SyncStatus.synced,
        updatedAt: DateTime(2026, 1, 1),
      );
      final newer = _feature(
        id: 'talhao-novo',
        clienteId: 'cliente-1',
        syncStatus: SyncStatus.synced,
        updatedAt: DateTime(2026, 6, 1),
      );
      final repository = _MemoryDrawingRepository([older, newer]);
      final controller = DrawingController(repository: repository);
      addTearDown(controller.dispose);

      await controller.loadFeatures();
      await _drainLoads();

      expect(controller.features.map((feature) => feature.id), ['talhao-novo']);
      final hidden = repository.rows.singleWhere(
        (feature) => feature.id == 'talhao-velho',
      );
      expect(hidden.properties.ativo, isFalse);
      expect(hidden.properties.syncStatus, SyncStatus.pending_sync);
    },
  );

  test('carga mantém talhões com nomes diferentes na mesma geometria', () async {
    final talhao6 = _feature(
      id: 'talhao-6',
      nome: 'Talhão 6',
      clienteId: 'cliente-1',
      syncStatus: SyncStatus.synced,
      updatedAt: DateTime(2026, 1, 1),
    );
    final th2 = _feature(
      id: 'th-2',
      nome: 'Th 2',
      clienteId: 'cliente-1',
      syncStatus: SyncStatus.synced,
      updatedAt: DateTime(2026, 6, 1),
    );
    final repository = _MemoryDrawingRepository([talhao6, th2]);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);

    await controller.loadFeatures();
    await _drainLoads();

    expect(controller.features.map((f) => f.id).toSet(), {'talhao-6', 'th-2'});
    expect(repository.active, hasLength(2));
  });

  test('campo de teste na mesma área do talhão permanece', () async {
    final talhao = _feature(
      id: 'talhao',
      clienteId: 'cliente-1',
      updatedAt: DateTime(2026, 1, 1),
    );
    final teste = _feature(
      id: 'teste',
      clienteId: 'cliente-1',
      tipo: DrawingType.teste,
      updatedAt: DateTime(2026, 6, 1),
    );
    final repository = _MemoryDrawingRepository([talhao, teste]);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);

    await controller.loadFeatures();
    await _drainLoads();

    expect(controller.features.map((feature) => feature.id).toSet(), {
      'talhao',
      'teste',
    });
  });

  test('mesma geometria de outro cliente permanece', () async {
    final first = _feature(
      id: 'talhao-a',
      clienteId: 'cliente-1',
      updatedAt: DateTime(2026, 1, 1),
    );
    final second = _feature(
      id: 'talhao-b',
      clienteId: 'cliente-2',
      updatedAt: DateTime(2026, 6, 1),
    );
    final repository = _MemoryDrawingRepository([first, second]);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);

    await controller.loadFeatures();
    await _drainLoads();

    expect(controller.features, hasLength(2));
  });

  test('desfazer recoloca talhão sincronizado excluído', () async {
    final original = _feature(
      id: 'talhao-a',
      clienteId: 'cliente-1',
      syncStatus: SyncStatus.synced,
    );
    final repository = _MemoryDrawingRepository([original]);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    await _drainLoads();

    controller.deleteFeature('talhao-a');
    expect(controller.features, isEmpty);

    controller.restoreFeature(original);
    await _drainLoads();

    expect(controller.features, hasLength(1));
    expect(controller.features.single.properties.ativo, isTrue);
    expect(
      controller.features.single.properties.syncStatus,
      SyncStatus.pending_sync,
    );
    expect(repository.rows.single.properties.ativo, isTrue);
    expect(
      repository.rows.single.properties.syncStatus,
      SyncStatus.pending_sync,
    );
    expect(repository.areaUpdates, 1);
  });

  test('desfazer ganha do delete ainda em voo', () async {
    final original = _feature(id: 'talhao-a', syncStatus: SyncStatus.synced);
    final gate = Completer<void>();
    final repository = _MemoryDrawingRepository([original], deleteGate: gate);
    final controller = DrawingController(repository: repository);
    addTearDown(controller.dispose);
    await controller.loadFeatures();
    await _drainLoads();

    controller.deleteFeature('talhao-a');
    await Future<void>.delayed(Duration.zero);
    expect(repository.deleteEntered, 1);
    expect(controller.features, isEmpty);

    controller.restoreFeature(original);
    gate.complete();
    await _drainLoads();

    expect(controller.features, hasLength(1));
    expect(controller.features.single.properties.ativo, isTrue);
    expect(repository.rows.single.properties.ativo, isTrue);
    expect(
      repository.rows.single.properties.syncStatus,
      SyncStatus.pending_sync,
    );
  });
}

Future<void> _drainLoads() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

class _MemoryDrawingRepository extends DrawingRepository {
  _MemoryDrawingRepository(
    this.rows, {
    this.delay = Duration.zero,
    this.deleteGate,
  });

  final List<DrawingFeature> rows;
  final Duration delay;
  final Completer<void>? deleteGate;
  int deleteEntered = 0;
  int areaUpdates = 0;

  List<DrawingFeature> get active =>
      rows.where((feature) => feature.properties.ativo).toList();

  @override
  Future<List<DrawingFeature>> getAllFeatures() async => active;

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => [];

  @override
  Future<double> getTotalAreaByClienteId(String clienteId) async => 4;

  @override
  Future<void> updateClientAreaTotal(String clientId, double areaTotal) async {
    areaUpdates++;
  }

  @override
  Future<void> deleteFeature(String id) async {
    deleteEntered++;
    final gate = deleteGate;
    if (gate != null) await gate.future;
    final index = rows.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final feature = rows[index];
    if (feature.properties.syncStatus == SyncStatus.local_only) {
      rows.removeAt(index);
      return;
    }
    rows[index] = DrawingFeature(
      id: feature.id,
      geometry: feature.geometry,
      properties: feature.properties.copyWith(
        ativo: false,
        syncStatus: SyncStatus.deleted_local,
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> saveFeature(DrawingFeature feature) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final index = rows.indexWhere((item) => item.id == feature.id);
    if (index == -1) {
      rows.add(feature);
    } else {
      rows[index] = feature;
    }
  }
}

DrawingFeature _feature({
  required String id,
  double areaHa = 10,
  int versao = 1,
  String? versaoAnteriorId,
  String? clienteId,
  String nome = 'Talhão Novo',
  DrawingType tipo = DrawingType.talhao,
  SyncStatus syncStatus = SyncStatus.local_only,
  DateTime? updatedAt,
}) {
  final now = updatedAt ?? DateTime(2026);
  return DrawingFeature(
    id: id,
    geometry: DrawingPolygon(
      coordinates: const [
        [
          [-0.01, -0.01],
          [0.01, -0.01],
          [0.01, 0.01],
          [-0.01, 0.01],
          [-0.01, -0.01],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: nome,
      tipo: tipo,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'user-1',
      autorTipo: AuthorType.consultor,
      clienteId: clienteId,
      areaHa: areaHa,
      versao: versao,
      versaoAnteriorId: versaoAnteriorId,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      syncStatus: syncStatus,
    ),
  );
}
