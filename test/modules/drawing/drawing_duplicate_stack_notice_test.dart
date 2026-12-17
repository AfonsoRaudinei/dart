import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_duplicate_stack_notice.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/services/drawing_feature_crud_service.dart';

DrawingPolygon _square() => DrawingPolygon(
  coordinates: [
    [
      [0.0, 0.0],
      [0.01, 0.0],
      [0.01, 0.01],
      [0.0, 0.0],
    ],
  ],
);

void main() {
  const crud = DrawingFeatureCrudService();

  test('buildDuplicateStackNotice só quando mesmo nome e contorno', () {
    final sameNameA = crud.buildFeature(
      geometry: _square(),
      nome: 'Dup',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      autorId: 'u',
      autorTipo: AuthorType.consultor,
      clienteId: 'c',
    );
    final sameNameB = crud.buildFeature(
      geometry: _square(),
      nome: 'Dup',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      autorId: 'u',
      autorTipo: AuthorType.consultor,
      clienteId: 'c',
    );
    expect(
      buildDuplicateStackNotice([sameNameA, sameNameB]),
      contains('Dup'),
    );

    final otherName = crud.buildFeature(
      geometry: _square(),
      nome: 'Outro',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      autorId: 'u',
      autorTipo: AuthorType.consultor,
      clienteId: 'c',
    );
    expect(
      buildDuplicateStackNotice([sameNameA, otherName]),
      isNull,
    );
  });
}