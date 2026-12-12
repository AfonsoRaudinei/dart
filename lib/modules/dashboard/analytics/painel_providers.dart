import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_client_lookup_provider.dart';
import '../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../core/contracts/i_field_lookup_provider.dart';
import '../../../core/contracts/i_ndvi_latest_lookup_provider.dart';
import '../../../core/contracts/i_occurrence_read_provider.dart';
import '../../../core/contracts/i_visit_session_lookup_provider.dart';
import 'painel_loader.dart';
import 'painel_models.dart';

/// Agregação do cliente escolhido. Sem id, só a lista para escolher.
/// Sai da memória quando a tela fecha.
final painelSnapshotProvider = FutureProvider.autoDispose
    .family<PainelSnapshot, String?>((ref, clientId) {
      return loadPainelSnapshot(
        clients: ref.watch(clientLookupProvider),
        occurrences: ref.watch(occurrenceReadProvider),
        fields: ref.watch(iFieldLookupProvider),
        farms: ref.watch(iFarmLookupProvider),
        visits: ref.watch(visitSessionLookupProvider),
        ndvi: ref.watch(ndviLatestLookupProvider),
        clientId: clientId,
        now: DateTime.now(),
      );
    });
