import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_drawing_visible_field_resolver_provider.dart';
import '../../../core/state/map_ndvi_overlay.dart';
import '../domain/models/drawing_models.dart';
import 'controllers/drawing_controller.dart';
import 'providers/drawing_compact_ui_provider.dart';

/// Handlers compartilhados entre a toolbar compacta no mapa e o [DrawingSheet].
class DrawingCompactSelectionActions {
  const DrawingCompactSelectionActions._();

  static Future<void> showNdviMap(
    WidgetRef ref,
    DrawingFeature feature, {
    VoidCallback? onCollapseWhileEditing,
  }) async {
    if (feature.id.isEmpty) return;
    final visible =
        await ref
            .read(drawingVisibleFieldResolverProvider)
            .resolveVisibleFieldId(feature.id) ??
        feature.id;
    ref.read(mapNdviOverlayFieldIdProvider.notifier).state = visible;
    ref.read(mapNdviMonochromeEnabledProvider.notifier).state = false;
    ref.invalidate(mapNdviOverlaySummaryProvider);
    onCollapseWhileEditing?.call();
  }

  static Future<void> showMonochromeMap(
    WidgetRef ref,
    DrawingFeature feature, {
    VoidCallback? onCollapseWhileEditing,
  }) async {
    if (feature.id.isEmpty) return;
    final visible =
        await ref
            .read(drawingVisibleFieldResolverProvider)
            .resolveVisibleFieldId(feature.id) ??
        feature.id;
    final currentField = ref.read(mapNdviOverlayFieldIdProvider);
    final currentMono = ref.read(mapNdviMonochromeEnabledProvider);
    final nextMono = !(currentField == visible && currentMono);
    ref.read(mapNdviOverlayFieldIdProvider.notifier).state = visible;
    ref.read(mapNdviMonochromeEnabledProvider.notifier).state = nextMono;
    ref.invalidate(mapNdviOverlaySummaryProvider);
    onCollapseWhileEditing?.call();
  }

  static void editGeometry(DrawingController controller) {
    controller.startEditMode();
  }

  static void startHoleCut(DrawingController controller) {
    controller.startHoleCut();
  }

  static Future<void> startHoleCutFromEdit(DrawingController controller) {
    return controller.startHoleCutFromEdit();
  }

  static void startHoleCutFromDrawing(DrawingController controller) {
    controller.startHoleCutFromDrawing();
  }

  static void requestMetadataSheet(WidgetRef ref) {
    ref.read(drawingCompactOpenMetadataProvider.notifier).state = true;
  }
}
