import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_field_refresh_provider.dart';

/// Baixa o NDVI do talhão de novo. O cache só é trocado se o download chegar.
Future<void> refreshNdviForField(WidgetRef ref, String fieldId) async {
  await ref.read(ndviFieldRefreshProvider).clearCacheAndReload(fieldId);
}
