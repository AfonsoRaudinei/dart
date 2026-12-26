import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_client_lookup_provider.dart';
import '../../../core/contracts/i_farm_lookup_provider.dart';
import '../../../core/contracts/i_field_lookup_provider.dart';
import '../../../core/contracts/i_ndvi_latest_lookup_provider.dart';
import '../../../core/contracts/i_ndvi_series_lookup.dart';
import '../../../core/contracts/i_ndvi_series_lookup_provider.dart';
import '../../../core/contracts/i_occurrence_read_provider.dart';
import '../../../core/contracts/i_visit_session_lookup_provider.dart';
import 'painel_evolution.dart';
import 'painel_evolution_loader.dart';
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

/// Período dos gráficos de evolução. Sai da memória com a tela.
final painelPeriodProvider = StateProvider.autoDispose<PainelPeriodOption>(
  (ref) => PainelPeriodOption.d30,
);

/// Mostrar os gráficos de evolução no Resumo da lavoura. Ligado por padrão;
/// sai da memória com a tela (não é preferência salva).
final painelEvolutionVisibleProvider = StateProvider.autoDispose<bool>(
  (ref) => true,
);

/// Evolução do cliente no período (ADR-084). NDVI só do cache local.
final painelEvolutionProvider = FutureProvider.autoDispose
    .family<PainelEvolution, ({String clientId, PainelPeriodOption option})>((
      ref,
      key,
    ) {
      INdviSeriesLookup? ndvi;
      try {
        ndvi = ref.watch(ndviSeriesLookupProvider);
      } catch (_) {
        // Sem adapter registrado: evolução só com as ocorrências.
      }
      return loadPainelEvolution(
        clients: ref.watch(clientLookupProvider),
        occurrences: ref.watch(occurrenceReadProvider),
        fields: ref.watch(iFieldLookupProvider),
        farms: ref.watch(iFarmLookupProvider),
        ndvi: ndvi,
        clientId: key.clientId,
        option: key.option,
        now: DateTime.now(),
      );
    });
