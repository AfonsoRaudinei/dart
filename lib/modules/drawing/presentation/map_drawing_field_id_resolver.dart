import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/drawing_visible_field_id.dart';
import 'providers/drawing_provider.dart';

/// Resolve id de talhão usado em NDVI, rotas do mapa e ficha.
Future<String?> resolveVisibleMapDrawingFieldId(
  Ref ref,
  String fieldId,
) async {
  if (fieldId.isEmpty) return null;

  final active = ref.read(drawingControllerProvider).features;
  final fromActive = resolveVisibleDrawingId(
    fieldId: fieldId,
    activeFeatures: active,
  );
  if (fromActive != null) return fromActive;

  final stored = await ref.read(drawingRepositoryProvider).getFeatureById(
    fieldId,
  );
  return resolveVisibleDrawingId(
    fieldId: fieldId,
    activeFeatures: active,
    storedById: stored,
  );
}

final effectiveMapDrawingFieldIdProvider = FutureProvider.family<String?, String>(
  (ref, fieldId) => resolveVisibleMapDrawingFieldId(ref, fieldId),
);