import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/domain/point_in_field_geometry.dart';
import 'package:soloforte_app/modules/drawing/data/data_sources/drawing_local_store.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/infra/field_lookup_adapter.dart';

void main() {
  group('FieldLookupAdapter.listByFarmId', () {
    test('exclui tipo teste e mantém talhões da fazenda', () async {
      const farmId = 'farm-a';
      final store = _InMemoryDrawingStore([
        _drawing(id: 'tal-1', farmId: farmId, tipo: DrawingType.talhao),
        _drawing(id: 'test-1', farmId: farmId, tipo: DrawingType.teste),
        _drawing(id: 'tal-2', farmId: 'farm-b', tipo: DrawingType.talhao),
      ]);
      final adapter = FieldLookupAdapter(store);

      final result = await adapter.listByFarmId(farmId);

      expect(result.map((f) => f.id).toList(), ['tal-1']);
    });

    test('fazenda só com testes retorna lista vazia', () async {
      const farmId = 'farm-c';
      final store = _InMemoryDrawingStore([
        _drawing(id: 'test-2', farmId: farmId, tipo: DrawingType.teste),
      ]);
      final adapter = FieldLookupAdapter(store);

      final result = await adapter.listByFarmId(farmId);

      expect(result, isEmpty);
    });
  });

  group('FieldLookupAdapter.listAll', () {
    test('devolve os desenhos com geometria e cliente, sem testes', () async {
      final adapter = FieldLookupAdapter(
        _InMemoryDrawingStore([
          _drawing(id: 'tal-1', farmId: 'farm-a', tipo: DrawingType.talhao),
          _drawing(id: 'test-1', farmId: 'farm-a', tipo: DrawingType.teste),
        ]),
      );

      final result = await adapter.listAll();

      expect(result.map((f) => f.id).toList(), ['tal-1']);
      expect(
        pointInFieldGeometry(result.single.geometry, lat: 0.5, lng: 0.5),
        isTrue,
      );
    });
  });

  group('FieldLookupAdapter plantio ADR-084', () {
    test('expõe plantio, emergência e ciclo gravados no desenho', () async {
      final adapter = FieldLookupAdapter(
        _InMemoryDrawingStore([
          _drawing(
            id: 'tal-1',
            farmId: 'farm-a',
            tipo: DrawingType.talhao,
            dataPlantio: '2026-10-05',
            dataEmergencia: '2026-10-12',
            cicloDias: 120,
          ),
        ]),
      );

      final field = await adapter.findById('tal-1');

      expect(field!.dataPlantio, DateTime(2026, 10, 5));
      expect(field.dataEmergencia, DateTime(2026, 10, 12));
      expect(field.cicloDias, 120);
    });

    test('sem datas ou com texto inválido fica null', () async {
      final adapter = FieldLookupAdapter(
        _InMemoryDrawingStore([
          _drawing(
            id: 'tal-2',
            farmId: 'farm-a',
            tipo: DrawingType.talhao,
            dataPlantio: 'ontem',
          ),
        ]),
      );

      final field = (await adapter.listAll()).single;

      expect(field.dataPlantio, isNull);
      expect(field.dataEmergencia, isNull);
      expect(field.cicloDias, isNull);
    });
  });
}

class _InMemoryDrawingStore extends DrawingLocalStore {
  _InMemoryDrawingStore(this._features);

  final List<DrawingFeature> _features;

  @override
  Future<List<DrawingFeature>> getAll() async => _features;

  @override
  Future<DrawingFeature?> getById(String id) async {
    for (final feature in _features) {
      if (feature.id == id) return feature;
    }
    return null;
  }
}

DrawingFeature _drawing({
  required String id,
  required String farmId,
  required DrawingType tipo,
  String? dataPlantio,
  String? dataEmergencia,
  int? cicloDias,
}) {
  final now = DateTime.utc(2026, 11, 21);
  return DrawingFeature(
    id: id,
    geometry: DrawingPolygon(
      coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 1.0],
          [0.0, 0.0],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: id,
      tipo: tipo,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.aprovado,
      autorId: 'user',
      autorTipo: AuthorType.consultor,
      areaHa: 1,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      fazendaId: farmId,
      dataPlantio: dataPlantio,
      dataEmergencia: dataEmergencia,
      cicloDias: cicloDias,
    ),
  );
}
