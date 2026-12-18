import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/ui/screens/map/layers/field_ndvi_overlay_layer.dart';

List<List<double>> _square(double west, double south) => [
  [west, south],
  [west + 1, south],
  [west + 1, south + 1],
  [west, south + 1],
  [west, south],
];

DrawingFeature _feature(DrawingGeometry geometry) {
  final now = DateTime(2026);
  return DrawingFeature(
    id: 'f1',
    geometry: geometry,
    properties: DrawingProperties(
      nome: 'Th 1',
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'user-1',
      autorTipo: AuthorType.consultor,
      areaHa: 1,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.synced,
    ),
  );
}

void main() {
  final camera = MapCamera(
    crs: const Epsg3857(),
    center: const LatLng(0, 0),
    zoom: 6,
    rotation: 0,
    nonRotatedSize: const math.Point<double>(400, 800),
  );

  Rect rectOf(LatLng southWest, LatLng northEast) => Rect.fromPoints(
    camera.getOffsetFromOrigin(LatLng(northEast.latitude, southWest.longitude)),
    camera.getOffsetFromOrigin(LatLng(southWest.latitude, northEast.longitude)),
  );

  test('talhão com duas partes: a imagem cobre as duas', () {
    final rings = ndviOverlayRingsForField([
      _feature(
        DrawingMultiPolygon(
          coordinates: [
            [_square(0, 0)],
            [_square(3, 2)],
          ],
        ),
      ),
    ], 'f1');

    expect(rings, hasLength(2));
    expect(
      fieldNdviRasterImageRect(camera, rings),
      rectOf(const LatLng(0, 0), const LatLng(3, 4)),
    );
  });

  test('polígono com furo usa só o contorno externo', () {
    final rings = ndviOverlayRingsForField([
      _feature(
        DrawingPolygon(
          coordinates: [
            _square(0, 0),
            [
              [0.2, 0.2],
              [0.4, 0.2],
              [0.4, 0.4],
              [0.2, 0.2],
            ],
          ],
        ),
      ),
    ], 'f1');

    expect(rings, hasLength(1));
    expect(
      fieldNdviRasterImageRect(camera, rings),
      rectOf(const LatLng(0, 0), const LatLng(1, 1)),
    );
  });

  test('outro talhão não tem contorno', () {
    expect(
      ndviOverlayRingsForField([
        _feature(DrawingPolygon(coordinates: [_square(0, 0)])),
      ], 'f2'),
      isEmpty,
    );
  });
}
