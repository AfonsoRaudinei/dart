import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_geometry_identity.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/services/drawing_feature_crud_service.dart';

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

void main() {
  const crud = DrawingFeatureCrudService();

  group('drawingGeometryIdentityKey', () {
    test('ignora nome — só tipo, cliente e geometria', () {
      final a = crud.buildFeature(
        geometry: _square(),
        nome: 'Talhão 6',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        autorId: 'u',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      final b = crud.buildFeature(
        geometry: _square(),
        nome: 'Th 2',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.importacao_kml,
        autorId: 'u',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      expect(
        drawingGeometryIdentityKey(
          tipo: a.properties.tipo,
          clienteId: a.properties.clienteId,
          geometry: a.geometry,
        ),
        equals(
          drawingGeometryIdentityKey(
            tipo: b.properties.tipo,
            clienteId: b.properties.clienteId,
            geometry: b.geometry,
          ),
        ),
      );
    });
  });

  group('findActiveFeatureWithSameGeometry', () {
    test('não encontra inativo', () {
      final active = crud.buildFeature(
        geometry: _square(),
        nome: 'A',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        autorId: 'u',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );
      final inactive = DrawingFeature(
        id: 'x',
        geometry: active.geometry,
        properties: active.properties.copyWith(ativo: false),
      );

      final hit = findActiveFeatureWithSameGeometry(
        candidates: [inactive],
        tipo: DrawingType.talhao,
        clienteId: 'cli-1',
        geometry: _square(),
      );
      expect(hit, isNull);
    });

    test('retorna ativo com mesma geometria e cliente', () {
      final existing = crud.buildFeature(
        geometry: _square(),
        nome: 'Existente',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        autorId: 'u',
        autorTipo: AuthorType.consultor,
        clienteId: 'cli-1',
      );

      final hit = findActiveFeatureWithSameGeometry(
        candidates: [existing],
        tipo: DrawingType.talhao,
        clienteId: 'cli-1',
        geometry: _square(),
      );
      expect(hit?.id, equals(existing.id));
    });
  });
}