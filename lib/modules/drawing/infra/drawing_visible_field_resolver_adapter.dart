import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_drawing_visible_field_resolver.dart';

import '../presentation/map_drawing_field_id_resolver.dart';

class DrawingVisibleFieldResolverAdapter implements IDrawingVisibleFieldResolver {
  const DrawingVisibleFieldResolverAdapter(this._ref);

  final Ref _ref;

  @override
  Future<String?> resolveVisibleFieldId(String fieldId) {
    return resolveVisibleMapDrawingFieldId(_ref, fieldId);
  }
}