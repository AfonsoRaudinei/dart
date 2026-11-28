import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/core/contracts/ndvi_latest_summary.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/ui/components/map/map_ndvi_color_legend.dart';

/// Raster NDVI do talhão aberto pela ficha, entre os tiles e o contorno.
class FieldNdviOverlayLayer extends ConsumerWidget {
  const FieldNdviOverlayLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fieldId = ref.watch(mapNdviOverlayFieldIdProvider);
    final monochrome = ref.watch(mapNdviMonochromeEnabledProvider);
    final summary = ref.watch(mapNdviOverlaySummaryProvider).asData?.value;
    if (fieldId == null || !mapNdviSummaryCoversField(summary)) {
      return const SizedBox.shrink();
    }

    final controller = ref.watch(drawingControllerProvider);
    final vertices = _verticesFor(controller.features, fieldId);
    final hasProcessedGreenMask = monochrome && _hasExistingGreenMask(summary!);
    final image = _imageProvider(summary!, monochrome: monochrome);
    if (vertices.length < 3 || image == null) {
      return const SizedBox.shrink();
    }

    return _ClippedFieldNdviOverlay(
      imageProvider: image,
      vertices: vertices,
      applyMonochromeFilter: monochrome && !hasProcessedGreenMask,
      showColorLegend: !monochrome,
    );
  }

  bool _hasExistingGreenMask(NdviLatestSummary summary) {
    final maskPath = summary.greenMaskLocalPath;
    return maskPath != null &&
        maskPath.isNotEmpty &&
        File(maskPath).existsSync();
  }

  ImageProvider<Object>? _imageProvider(
    NdviLatestSummary summary, {
    required bool monochrome,
  }) {
    if (monochrome) {
      final maskPath = summary.greenMaskLocalPath;
      if (maskPath != null && maskPath.isNotEmpty) {
        final maskFile = File(maskPath);
        if (maskFile.existsSync()) return FileImage(maskFile);
      }
    }
    final path = summary.localPath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) return FileImage(file);
    }
    final url = summary.imageUrl?.trim();
    if (url != null && url.isNotEmpty) return NetworkImage(url);
    return null;
  }

  List<LatLng> _verticesFor(List<DrawingFeature> features, String fieldId) {
    for (final feature in features) {
      if (feature.id != fieldId) continue;
      final geometry = feature.geometry;
      if (geometry is DrawingPolygon && geometry.coordinates.isNotEmpty) {
        return _ring(geometry.coordinates.first);
      }
      if (geometry is DrawingMultiPolygon &&
          geometry.coordinates.isNotEmpty &&
          geometry.coordinates.first.isNotEmpty) {
        return _ring(geometry.coordinates.first.first);
      }
    }
    return const [];
  }

  List<LatLng> _ring(List<List<double>> ring) {
    return [
      for (final point in ring)
        if (point.length >= 2) LatLng(point[1], point[0]),
    ];
  }
}

class _ClippedFieldNdviOverlay extends StatelessWidget {
  const _ClippedFieldNdviOverlay({
    required this.imageProvider,
    required this.vertices,
    this.applyMonochromeFilter = false,
    this.showColorLegend = false,
  });

  final ImageProvider<Object> imageProvider;
  final List<LatLng> vertices;
  final bool applyMonochromeFilter;
  final bool showColorLegend;

  static const double _legendGap = 8;

  static const ColorFilter _monochromeColorFilter = ColorFilter.matrix(<double>[
    0.299,
    0.587,
    0.114,
    0,
    0,
    0.299,
    0.587,
    0.114,
    0,
    0,
    0.299,
    0.587,
    0.114,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final bounds = LatLngBounds.fromPoints(vertices);
    final northWest = camera.getOffsetFromOrigin(bounds.northWest);
    final southEast = camera.getOffsetFromOrigin(bounds.southEast);
    final polygon = [
      for (final vertex in vertices) camera.getOffsetFromOrigin(vertex),
    ];

    Widget imageWidget = Image(
      image: imageProvider,
      fit: BoxFit.fill,
      gaplessPlayback: true,
    );
    if (applyMonochromeFilter) {
      imageWidget = ColorFiltered(
        colorFilter: _monochromeColorFilter,
        child: imageWidget,
      );
    }

    final imageLeft = math.min(northWest.dx, southEast.dx);
    final imageTop = math.min(northWest.dy, southEast.dy);
    final imageWidth = (northWest.dx - southEast.dx).abs();
    final imageHeight = (northWest.dy - southEast.dy).abs();
    final imageRect = Rect.fromLTWH(
      imageLeft,
      imageTop,
      imageWidth,
      imageHeight,
    );

    // Mesmo espaço dos polígonos: offsets não rotacionados + MobileLayerTransformer.
    // Sem o transformer a imagem fica na tela enquanto o mapa gira.
    final raster = MobileLayerTransformer(
      child: ClipPath(
        key: const Key('map-ndvi-overlay'),
        clipper: _FieldNdviClipper(polygon),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: imageLeft,
              top: imageTop,
              width: imageWidth,
              height: imageHeight,
              child: imageWidget,
            ),
          ],
        ),
      ),
    );
    if (!showColorLegend) return raster;

    // Irmã do transformer, no Stack da viewport: sem Transform.rotate, a faixa
    // fica em pé e o vão é medido na tela, fora da AABB do raster.
    final placement = placeNdviColorLegend(
      rotationRad: camera.rotationRad,
      viewportWidth: camera.nonRotatedSize.x,
      viewportHeight: camera.nonRotatedSize.y,
      rotatedWidth: camera.size.x,
      rotatedHeight: camera.size.y,
      imageRect: imageRect,
      legendHeight: MapNdviColorLegend.stripHeight,
      gap: _legendGap,
      rightReserve: kMapActionColumnRightInset + kMapActionColumnButtonSize,
    );
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        raster,
        Positioned(
          top: placement.top,
          left: placement.left,
          right: placement.right,
          child: MapNdviColorLegend(
            labelsToTheRight: placement.labelsToTheRight,
          ),
        ),
      ],
    );
  }
}

/// Onde a faixa de cores senta na viewport, já em coordenadas de tela.
@visibleForTesting
class NdviLegendScreenPlacement {
  const NdviLegendScreenPlacement({
    required this.labelsToTheRight,
    required this.top,
    this.left,
    this.right,
  });

  /// Texto à direita dos blocos. Na tela, isso é a legenda à esquerda do raster.
  final bool labelsToTheRight;
  final double top;
  final double? left;
  final double? right;
}

/// Projeta um ponto do filho do [MobileLayerTransformer] para a viewport.
///
/// A caixa rotacionada (`rotatedWidth`/`rotatedHeight` = `camera.size`) é um
/// [OverflowBox] centrado na viewport e gira no próprio centro, no mesmo
/// sentido de [Transform.rotate] (horário, Y para baixo). Rotação 0 é
/// identidade quando a caixa coincide com a viewport.
@visibleForTesting
Offset projectNdviLayerPoint({
  required Offset layerPoint,
  required double rotationRad,
  required double viewportWidth,
  required double viewportHeight,
  required double rotatedWidth,
  required double rotatedHeight,
}) {
  final origin = Offset(
    (viewportWidth - rotatedWidth) / 2,
    (viewportHeight - rotatedHeight) / 2,
  );
  final center = Offset(rotatedWidth / 2, rotatedHeight / 2);
  final delta = layerPoint - center;
  final cos = math.cos(rotationRad);
  final sin = math.sin(rotationRad);
  final rotated = Offset(
    delta.dx * cos - delta.dy * sin,
    delta.dx * sin + delta.dy * cos,
  );
  return origin + center + rotated;
}

/// Lado da AABB de tela com mais folga. Empate fica à esquerda, longe da
/// coluna direita. A borda que encosta no raster fica a [gap] da AABB; o miolo
/// cresce para fora. [top] centraliza e só é limitado na vertical.
@visibleForTesting
NdviLegendScreenPlacement placeNdviColorLegend({
  required double rotationRad,
  required double viewportWidth,
  required double viewportHeight,
  required double rotatedWidth,
  required double rotatedHeight,
  required Rect imageRect,
  required double legendHeight,
  double gap = 8,
  double rightReserve = 0,
}) {
  Offset project(Offset layerPoint) {
    return projectNdviLayerPoint(
      layerPoint: layerPoint,
      rotationRad: rotationRad,
      viewportWidth: viewportWidth,
      viewportHeight: viewportHeight,
      rotatedWidth: rotatedWidth,
      rotatedHeight: rotatedHeight,
    );
  }

  var minX = double.infinity;
  var maxX = double.negativeInfinity;
  var minY = double.infinity;
  var maxY = double.negativeInfinity;
  for (final corner in <Offset>[
    imageRect.topLeft,
    imageRect.topRight,
    imageRect.bottomLeft,
    imageRect.bottomRight,
  ]) {
    final screen = project(corner);
    minX = math.min(minX, screen.dx);
    maxX = math.max(maxX, screen.dx);
    minY = math.min(minY, screen.dy);
    maxY = math.max(maxY, screen.dy);
  }

  final spaceLeft = minX;
  final spaceRight = viewportWidth - rightReserve - maxX;
  final onScreenLeft = spaceLeft >= spaceRight;
  final maxTop = math.max(0.0, viewportHeight - legendHeight);
  final top = ((minY + maxY) / 2 - legendHeight / 2)
      .clamp(0.0, maxTop)
      .toDouble();

  if (onScreenLeft) {
    return NdviLegendScreenPlacement(
      labelsToTheRight: true,
      top: top,
      right: viewportWidth - (minX - gap),
    );
  }
  return NdviLegendScreenPlacement(
    labelsToTheRight: false,
    top: top,
    left: maxX + gap,
  );
}

class _FieldNdviClipper extends CustomClipper<Path> {
  const _FieldNdviClipper(this.points);

  final List<Offset> points;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (points.length < 3) return path;
    path.addPolygon(points, true);
    return path;
  }

  @override
  bool shouldReclip(covariant _FieldNdviClipper oldClipper) {
    return oldClipper.points != points;
  }
}
