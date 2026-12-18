import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'i_drawing_owned_copy_writer.dart';

/// Provider neutro de [IDrawingOwnedCopyWriter].
/// A implementação concreta deve ser registrada via ProviderScope.overrides.
final iDrawingOwnedCopyWriterProvider = Provider<IDrawingOwnedCopyWriter>((
  ref,
) {
  throw UnimplementedError(
    'iDrawingOwnedCopyWriterProvider: registrar adapter no ProviderScope.',
  );
});
