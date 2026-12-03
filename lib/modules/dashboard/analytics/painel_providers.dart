import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_client_lookup_provider.dart';
import '../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../core/contracts/i_field_lookup_provider.dart';
import '../../../core/contracts/i_occurrence_read_provider.dart';
import '../../../core/contracts/i_visit_session_lookup_provider.dart';
import 'painel_loader.dart';
import 'painel_models.dart';

/// Agregação do painel. Sai da memória quando a tela fecha.
final painelSnapshotProvider = FutureProvider.autoDispose<PainelSnapshot>((
  ref,
) {
  return loadPainelSnapshot(
    clients: ref.watch(clientLookupProvider),
    occurrences: ref.watch(occurrenceReadProvider),
    fields: ref.watch(iFieldLookupProvider),
    farms: ref.watch(iFarmLookupProvider),
    visits: ref.watch(visitSessionLookupProvider),
    now: DateTime.now(),
  );
});
