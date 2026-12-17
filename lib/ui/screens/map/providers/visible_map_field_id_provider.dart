import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/i_drawing_visible_field_resolver_provider.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';

/// Id de talhão visível no mapa (NDVI, vértices), via [IDrawingVisibleFieldResolver].
final visibleMapFieldIdProvider = FutureProvider.family<String?, String>(
  (ref, rawFieldId) {
    ref.watch(drawingControllerProvider);
    if (rawFieldId.isEmpty) return Future.value(null);
    return ref
        .read(drawingVisibleFieldResolverProvider)
        .resolveVisibleFieldId(rawFieldId)
        .then((resolved) => resolved ?? rawFieldId);
  },
);