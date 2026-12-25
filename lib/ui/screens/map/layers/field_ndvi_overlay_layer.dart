import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/core/contracts/ndvi_latest_summary.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/field_providers.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_state.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';
import 'package:soloforte_app/modules/visitas/presentation/controllers/visit_controller.dart';
import 'package:soloforte_app/ui/screens/map/providers/visible_map_field_id_provider.dart';
import 'package:soloforte_app/ui/components/map/map_ndvi_color_legend.dart';

/// Margem esquerda da faixa de cores, no canto inferior da viewport.
const double kFieldNdviLegendLeftInset = 8;

/// Folga acima do card alto (produtor ou visita): três linhas + padding.
const double kFieldNdviLegendTallContextCardClearance = 108;

/// Folga acima do card compacto do talhão selecionado.
const double kFieldNdviLegendCompactContextCardClearance = 72;

/// Folga entre a faixa e o chrome abaixo dela.
const double kFieldNdviLegendChromeGap = 8;

/// Raster NDVI do talhão aberto pela ficha, entre os tiles e o contorno.
class FieldNdviOverlayLayer extends ConsumerWidget {
  const FieldNdviOverlayLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawFieldId = ref.watch(mapNdviOverlayFieldIdProvider);
    final summary = ref.watch(mapNdviOverlaySummaryProvider).asData?.value;
    if (rawFieldId == null || !mapNdviSummaryCoversField(summary)) {
      return const SizedBox.shrink();
    }

    final fieldId = ref
        .watch(visibleMapFieldIdProvider(rawFieldId))
        .valueOrNull;
    if (fieldId == null || fieldId.isEmpty) {
      return const SizedBox.shrink();
    }

    final controller = ref.watch(drawingControllerProvider);
    final rings = ndviOverlayRingsForField(controller.features, fieldId);
    final image = ndviOverlayImageProvider(summary!);
    if (rings.isEmpty || image == null) {
      return const SizedBox.shrink();
    }

    return _ClippedFieldNdviOverlay(imageProvider: image, rings: rings);
  }
}

/// Faixa de cores NDVI fixa no canto inferior esquerdo da viewport.
class FieldNdviColorLegendLayer extends ConsumerWidget {
  const FieldNdviColorLegendLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rawFieldId = ref.watch(mapNdviOverlayFieldIdProvider);
    if (rawFieldId == null) {
      return const SizedBox.shrink();
    }

    final summary = ref.watch(mapNdviOverlaySummaryProvider).asData?.value;
    if (!mapNdviSummaryCoversField(summary)) {
      return const SizedBox.shrink();
    }

    final fieldId = ref
        .watch(visibleMapFieldIdProvider(rawFieldId))
        .valueOrNull;
    if (fieldId == null || fieldId.isEmpty) {
      return const SizedBox.shrink();
    }

    final controller = ref.watch(drawingControllerProvider);
    final rings = ndviOverlayRingsForField(controller.features, fieldId);
    final image = ndviOverlayImageProvider(summary!);
    if (rings.isEmpty || image == null) {
      return const SizedBox.shrink();
    }

    final isProdutor = ref.watch(currentUserRoleProvider).isProdutor;
    final visitSession = ref.watch(visitControllerProvider).valueOrNull;
    final selectedTalhaoId = ref.watch(selectedTalhaoIdProvider);
    final drawingMetrics = ref.watch(drawingMapMetricsProvider);
    final drawingToolbar =
        drawingMetrics.state == DrawingState.drawing ||
        drawingMetrics.state == DrawingState.editing ||
        (drawingMetrics.holeCutActive &&
            drawingMetrics.state == DrawingState.armed);

    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: MediaQuery.sizeOf(context).width,
      safeBottom: MediaQuery.paddingOf(context).bottom,
      rightReserve: kMapActionColumnRightInset + kMapActionColumnButtonSize,
      chromeClearance: fieldNdviLegendChromeClearance(
        tallContextCard: isProdutor || visitSession != null,
        compactContextCard: !isProdutor && selectedTalhaoId != null,
        drawingToolbar: drawingToolbar,
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        Positioned(
          left: placement.left,
          bottom: placement.bottom,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: placement.maxWidth),
            child: MapNdviColorLegend(
              labelsToTheRight: placement.labelsToTheRight,
              refined: ndviIsRefinedSource(summary.source),
            ),
          ),
        ),
      ],
    );
  }
}

/// Anel externo de cada parte do talhão. A imagem cobre todas elas: usar só a
/// primeira espremia o raster inteiro dentro de um pedaço.
List<List<LatLng>> ndviOverlayRingsForField(
  List<DrawingFeature> features,
  String fieldId,
) {
  for (final feature in features) {
    if (feature.id != fieldId) continue;
    final geometry = feature.geometry;
    final outerRings = switch (geometry) {
      DrawingPolygon() => geometry.coordinates.take(1),
      DrawingMultiPolygon() => geometry.coordinates.expand(
        (polygon) => polygon.take(1),
      ),
      _ => const <List<List<double>>>[],
    };
    return [
      for (final ring in outerRings.map(_ndviOverlayRing))
        if (ring.length >= 3) ring,
    ];
  }
  return const [];
}

List<LatLng> _ndviOverlayRing(List<List<double>> ring) {
  return [
    for (final point in ring)
      if (point.length >= 2) LatLng(point[1], point[0]),
  ];
}

ImageProvider<Object>? ndviOverlayImageProvider(NdviLatestSummary summary) {
  final path = summary.localPath;
  if (path != null && path.isNotEmpty) {
    final file = File(path);
    if (file.existsSync()) return FileImage(file);
  }
  final url = summary.imageUrl?.trim();
  if (url != null && url.isNotEmpty) return NetworkImage(url);
  return null;
}

@visibleForTesting
Rect fieldNdviRasterImageRect(MapCamera camera, List<List<LatLng>> rings) {
  final bounds = LatLngBounds.fromPoints([for (final ring in rings) ...ring]);
  final northWest = camera.getOffsetFromOrigin(bounds.northWest);
  final southEast = camera.getOffsetFromOrigin(bounds.southEast);
  final imageLeft = math.min(northWest.dx, southEast.dx);
  final imageTop = math.min(northWest.dy, southEast.dy);
  final imageWidth = (northWest.dx - southEast.dx).abs();
  final imageHeight = (northWest.dy - southEast.dy).abs();
  return Rect.fromLTWH(imageLeft, imageTop, imageWidth, imageHeight);
}

class _ClippedFieldNdviOverlay extends StatelessWidget {
  const _ClippedFieldNdviOverlay({
    required this.imageProvider,
    required this.rings,
  });

  final ImageProvider<Object> imageProvider;
  final List<List<LatLng>> rings;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final polygons = [
      for (final ring in rings)
        [for (final vertex in ring) camera.getOffsetFromOrigin(vertex)],
    ];
    final imageRect = fieldNdviRasterImageRect(camera, rings);
    final imageLeft = imageRect.left;
    final imageTop = imageRect.top;
    final imageWidth = imageRect.width;
    final imageHeight = imageRect.height;

    final imageWidget = Image(
      image: imageProvider,
      fit: BoxFit.fill,
      gaplessPlayback: true,
    );

    // Mesmo espaço dos polígonos: offsets não rotacionados + MobileLayerTransformer.
    // Sem o transformer a imagem fica na tela enquanto o mapa gira.
    return MobileLayerTransformer(
      child: ClipPath(
        key: const Key('map-ndvi-overlay'),
        clipper: _FieldNdviClipper(polygons),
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
  }
}

/// Canto inferior esquerdo da viewport. Independente do raster, do pan e da
/// rotação. [kMapContextCardBottomInset] livra o botão de atribuição.
@visibleForTesting
class NdviLegendCornerPlacement {
  const NdviLegendCornerPlacement({
    required this.left,
    required this.bottom,
    required this.maxWidth,
    required this.labelsToTheRight,
  });

  final double left;
  final double bottom;
  final double maxWidth;

  /// Texto à direita dos blocos, para a faixa de cores ficar na borda esquerda.
  final bool labelsToTheRight;
}

/// Folga extra acima da atribuição quando o canto já tem card ou toolbar.
///
/// Sem chrome, devolve 0 e a faixa fica em [kMapContextCardBottomInset].
@visibleForTesting
double fieldNdviLegendChromeClearance({
  required bool tallContextCard,
  required bool compactContextCard,
  required bool drawingToolbar,
}) {
  var clearance = 0.0;
  if (tallContextCard) {
    clearance +=
        kFieldNdviLegendTallContextCardClearance + kFieldNdviLegendChromeGap;
  }
  if (compactContextCard) {
    clearance +=
        kFieldNdviLegendCompactContextCardClearance + kFieldNdviLegendChromeGap;
  }
  if (drawingToolbar) {
    clearance +=
        kDrawingBottomToolbarHeight +
        kMapContextCardToolbarGap -
        kMapContextCardBottomInset;
  }
  return clearance;
}

/// Âncora fixa: esquerda [kFieldNdviLegendLeftInset], base safe-area +
/// [kMapContextCardBottomInset] + [chromeClearance]. A largura máxima deixa a
/// coluna direita livre.
@visibleForTesting
NdviLegendCornerPlacement pinNdviColorLegendToBottomLeft({
  required double viewportWidth,
  required double safeBottom,
  double left = kFieldNdviLegendLeftInset,
  double bottomInset = kMapContextCardBottomInset,
  double rightReserve = 0,
  double chromeClearance = 0,
}) {
  final maxWidth = math.max(0.0, viewportWidth - left - rightReserve);
  return NdviLegendCornerPlacement(
    left: left,
    bottom: safeBottom + bottomInset + chromeClearance,
    maxWidth: maxWidth,
    labelsToTheRight: true,
  );
}

class _FieldNdviClipper extends CustomClipper<Path> {
  const _FieldNdviClipper(this.polygons);

  final List<List<Offset>> polygons;

  @override
  Path getClip(Size size) {
    final path = Path();
    for (final points in polygons) {
      path.addPolygon(points, true);
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _FieldNdviClipper oldClipper) {
    return oldClipper.polygons != polygons;
  }
}
