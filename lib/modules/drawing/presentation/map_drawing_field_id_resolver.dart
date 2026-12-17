import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/drawing_visible_field_id.dart';
import '../domain/models/drawing_models.dart';
import 'providers/drawing_provider.dart';

/// Resolve id de talhão usado em NDVI, rotas do mapa e ficha.
Future<String?> resolveVisibleMapDrawingFieldId(
  Ref ref,
  String fieldId,
) {
  return _resolveVisibleMapDrawingFieldId(
    fieldId,
    readActiveFeatures: () => ref.read(drawingControllerProvider).features,
    readStoredById: (id) => ref.read(drawingRepositoryProvider).getFeatureById(id),
  );
}

Future<String?> resolveVisibleMapDrawingFieldIdFromWidget(
  WidgetRef ref,
  String fieldId,
) {
  return _resolveVisibleMapDrawingFieldId(
    fieldId,
    readActiveFeatures: () => ref.read(drawingControllerProvider).features,
    readStoredById: (id) => ref.read(drawingRepositoryProvider).getFeatureById(id),
  );
}

Future<String?> _resolveVisibleMapDrawingFieldId(
  String fieldId, {
  required List<DrawingFeature> Function() readActiveFeatures,
  required Future<DrawingFeature?> Function(String id) readStoredById,
}) async {
  if (fieldId.isEmpty) return null;

  final active = readActiveFeatures();
  final fromActive = resolveVisibleDrawingId(
    fieldId: fieldId,
    activeFeatures: active,
  );
  if (fromActive != null) return fromActive;

  final stored = await readStoredById(fieldId);
  return resolveVisibleDrawingId(
    fieldId: fieldId,
    activeFeatures: active,
    storedById: stored,
  );
}

final effectiveMapDrawingFieldIdProvider = FutureProvider.family<String?, String>(
  (ref, fieldId) {
    ref.watch(drawingControllerProvider);
    return resolveVisibleMapDrawingFieldId(ref, fieldId);
  },
);