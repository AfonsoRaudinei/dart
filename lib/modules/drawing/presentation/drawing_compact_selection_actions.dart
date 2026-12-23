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
    ref.read(mapNdviToolbarExpandedFieldIdProvider.notifier).state = visible;
    ref.invalidate(mapNdviOverlaySummaryProvider);
    onCollapseWhileEditing?.call();
  }

  /// Mesmo botão liga e desliga o overlay NDVI no mapa.
  static Future<void> toggleNdviMap(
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
    if (ref.read(mapNdviOverlayFieldIdProvider) == visible) {
      hideNdviMap(ref);
      return;
    }
    await showNdviMap(
      ref,
      feature,
      onCollapseWhileEditing: onCollapseWhileEditing,
    );
  }

  static void hideNdviMap(WidgetRef ref) {
    ref.read(mapNdviOverlayFieldIdProvider.notifier).state = null;
    ref.read(mapNdviToolbarExpandedFieldIdProvider.notifier).state = null;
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
