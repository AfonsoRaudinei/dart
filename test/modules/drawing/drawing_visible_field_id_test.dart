import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_visible_field_id.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

void main() {
  test('resolveVisibleDrawingId mapeia id inativo para gêmeo ativo', () {
    final inactive = _feature(id: 'antigo', nome: 'Talhão 6');
    final active = _feature(id: 'novo', nome: 'Th 2');

    expect(
      resolveVisibleDrawingId(
        fieldId: 'antigo',
        activeFeatures: [active],
        storedById: inactive,
      ),
      'novo',
    );
  });

  test('dedup distingue nomes diferentes na mesma geometria', () {
    final a = _feature(id: 'a', nome: 'Talhão 6');
    final b = _feature(id: 'b', nome: 'Th 2');
    expect(drawingGeometryDedupStackKey(a), isNot(drawingGeometryDedupStackKey(b)));
  });
}

DrawingFeature _feature({
  required String id,
  required String nome,
  String clienteId = 'cliente-1',
}) {
  return DrawingFeature(
    id: id,
    geometry: DrawingPolygon(
      coordinates: [
        [
          [0, 0],
          [0.01, 0],
          [0.01, 0.01],
          [0, 0.01],
          [0, 0],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: nome,
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.importacao_kml,
      status: DrawingStatus.rascunho,
      autorId: 'autor',
      autorTipo: AuthorType.consultor,
      clienteId: clienteId,
      areaHa: 10,
      ativo: true,
      versao: 1,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  );
}