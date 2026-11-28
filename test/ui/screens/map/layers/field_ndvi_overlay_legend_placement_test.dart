import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/screens/map/layers/field_ndvi_overlay_layer.dart';

void main() {
  const gap = 8.0;

  Rect screenAabb({
    required Rect imageRect,
    required double rotationRad,
    required double viewportWidth,
    required double viewportHeight,
    required double rotatedWidth,
    required double rotatedHeight,
  }) {
    final corners =
        [
          imageRect.topLeft,
          imageRect.topRight,
          imageRect.bottomLeft,
          imageRect.bottomRight,
        ].map(
          (point) => projectNdviLayerPoint(
            layerPoint: point,
            rotationRad: rotationRad,
            viewportWidth: viewportWidth,
            viewportHeight: viewportHeight,
            rotatedWidth: rotatedWidth,
            rotatedHeight: rotatedHeight,
          ),
        );
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final corner in corners) {
      minX = math.min(minX, corner.dx);
      minY = math.min(minY, corner.dy);
      maxX = math.max(maxX, corner.dx);
      maxY = math.max(maxY, corner.dy);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  /// A borda que encosta no raster fica exatamente [gap] fora da AABB.
  void expectAnchoredOutsideRaster({
    required NdviLegendScreenPlacement placement,
    required Rect aabb,
    required double viewportWidth,
  }) {
    if (placement.labelsToTheRight) {
      expect(placement.left, isNull);
      expect(placement.right, isNotNull);
      final facingEdge = viewportWidth - placement.right!;
      expect(facingEdge, aabb.left - gap);
    } else {
      expect(placement.right, isNull);
      expect(placement.left, aabb.right + gap);
    }
  }

  test('rotação 0 projeta o ponto da layer sem deslocar', () {
    const point = Offset(37, 81);
    final projected = projectNdviLayerPoint(
      layerPoint: point,
      rotationRad: 0,
      viewportWidth: 400,
      viewportHeight: 800,
      rotatedWidth: 400,
      rotatedHeight: 800,
    );
    expect(projected, point);
  });

  test('rotação pi/2 leva o ponto acima do centro para a direita', () {
    final projected = projectNdviLayerPoint(
      layerPoint: const Offset(100, 50),
      rotationRad: math.pi / 2,
      viewportWidth: 200,
      viewportHeight: 200,
      rotatedWidth: 200,
      rotatedHeight: 200,
    );
    expect(projected.dx, closeTo(150, 1e-9));
    expect(projected.dy, closeTo(100, 1e-9));
  });

  test('rotação 0 com folga à esquerda ancora a borda direita no vão', () {
    const viewportWidth = 400.0;
    const viewportHeight = 800.0;
    const legendHeight = 108.0;
    const rightReserve = 64.0;
    final imageRect = Rect.fromLTWH(150, 350, 100, 100);

    final placement = placeNdviColorLegend(
      rotationRad: 0,
      viewportWidth: viewportWidth,
      viewportHeight: viewportHeight,
      rotatedWidth: viewportWidth,
      rotatedHeight: viewportHeight,
      imageRect: imageRect,
      legendHeight: legendHeight,
      gap: gap,
      rightReserve: rightReserve,
    );

    expect(placement.labelsToTheRight, isTrue);
    expect(placement.left, isNull);
    expect(placement.right, viewportWidth - (imageRect.left - gap));
    expect(viewportWidth - placement.right!, imageRect.left - gap);
    expect(placement.top, imageRect.center.dy - legendHeight / 2);
  });

  test(
    'rotação 0 com raster colado na esquerda manda a legenda para a direita',
    () {
      const viewportWidth = 400.0;
      const viewportHeight = 800.0;
      final imageRect = Rect.fromLTWH(0, 300, 40, 80);

      final placement = placeNdviColorLegend(
        rotationRad: 0,
        viewportWidth: viewportWidth,
        viewportHeight: viewportHeight,
        rotatedWidth: viewportWidth,
        rotatedHeight: viewportHeight,
        imageRect: imageRect,
        legendHeight: 108,
        gap: gap,
        rightReserve: 64,
      );

      expect(placement.labelsToTheRight, isFalse);
      expect(placement.right, isNull);
      expect(placement.left, imageRect.right + gap);
    },
  );

  test('rotação pi/2 e pi mantêm a borda ancorada fora do raster por gap', () {
    const viewportWidth = 400.0;
    const viewportHeight = 800.0;
    const legendHeight = 108.0;

    final cases =
        <
          ({
            double rotationRad,
            double rotatedWidth,
            double rotatedHeight,
            Rect imageRect,
          })
        >[
          (
            rotationRad: math.pi / 2,
            rotatedWidth: viewportHeight,
            rotatedHeight: viewportWidth,
            imageRect: const Rect.fromLTWH(300, 80, 100, 60),
          ),
          (
            rotationRad: math.pi / 2,
            rotatedWidth: viewportHeight,
            rotatedHeight: viewportWidth,
            imageRect: const Rect.fromLTWH(200, 320, 80, 60),
          ),
          (
            rotationRad: math.pi,
            rotatedWidth: viewportWidth,
            rotatedHeight: viewportHeight,
            imageRect: const Rect.fromLTWH(40, 40, 80, 60),
          ),
        ];

    for (final c in cases) {
      final placement = placeNdviColorLegend(
        rotationRad: c.rotationRad,
        viewportWidth: viewportWidth,
        viewportHeight: viewportHeight,
        rotatedWidth: c.rotatedWidth,
        rotatedHeight: c.rotatedHeight,
        imageRect: c.imageRect,
        legendHeight: legendHeight,
        gap: gap,
      );
      final aabb = screenAabb(
        imageRect: c.imageRect,
        rotationRad: c.rotationRad,
        viewportWidth: viewportWidth,
        viewportHeight: viewportHeight,
        rotatedWidth: c.rotatedWidth,
        rotatedHeight: c.rotatedHeight,
      );
      expectAnchoredOutsideRaster(
        placement: placement,
        aabb: aabb,
        viewportWidth: viewportWidth,
      );
    }
  });

  test('legenda mais alta que a viewport cola no topo', () {
    final placement = placeNdviColorLegend(
      rotationRad: 0,
      viewportWidth: 400,
      viewportHeight: 800,
      rotatedWidth: 400,
      rotatedHeight: 800,
      imageRect: const Rect.fromLTWH(100, 500, 50, 50),
      legendHeight: 900,
    );
    expect(placement.top, 0);
  });
}
