import 'package:flutter/material.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../core/contracts/i_field_lookup.dart';
import '../../../../core/design/sf_icons.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/state/hidden_occurrence_categories_state.dart';
import '../../../../core/state/hidden_occurrences_state.dart';
import '../../../../core/state/map_state.dart';
import '../../../../core/domain/publicacao.dart';
import '../../../../modules/consultoria/occurrences/data/occurrence_sync_service.dart';
import '../../../../modules/consultoria/occurrences/domain/occurrence.dart';
import '../../../../modules/consultoria/occurrences/domain/occurrence_plantio_history.dart';
import '../../../../modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import '../../../../modules/produtor/data/producer_link_models.dart';
import '../../../screens/map/layers/linked_consultant_field_layer.dart';
import '../occurrence_category_map_filter.dart';
import '../occurrence_pins.dart';
import 'package:latlong2/latlong.dart';

/// Nomes de produtor para legendas em pins de área visitada.
final occurrenceAreaVisitadaClientLabelsProvider =
    FutureProvider<Map<String, String>>((ref) async {
      final occurrences = ref.watch(
        occurrencesListProvider.select((asyncOcc) {
          if (!asyncOcc.hasValue) return <Occurrence>[];
          return asyncOcc.value!;
        }),
      );

      final clientIds = <String>{};
      for (final occurrence in occurrences) {
        if (!isAreaVisitadaCategory(occurrence.category)) continue;
        final id = occurrence.clientId?.trim();
        if (id == null || id.isEmpty) continue;
        clientIds.add(id);
      }

      if (clientIds.isEmpty) return const {};

      final lookup = ref.read(clientLookupProvider);
      final linkedNames = <String, String>{
        for (final client
            in ref.watch(linkedConsultantMapClientsProvider).valueOrNull ??
                const [])
          client.link.clientId: client.name.trim(),
      };
      final labels = <String, String>{};
      for (final id in clientIds) {
        final client = await lookup.findById(id);
        final localName = client?.name.trim();
        final linkedName = linkedNames[id];
        final name = (localName != null && localName.isNotEmpty)
            ? localName
            : linkedName;
        if (name != null && name.isNotEmpty) {
          labels[id] = name;
        }
      }
      return labels;
    });

/// 🎯 PROVIDER DERIVADO: Markers de Publicações
///
/// Responsabilidades:
/// - Receber dados brutos (publicações)
/// - Projetar para LatLng
/// - Criar objetos Marker imutáveis
/// - Retornar lista não-growable
///
/// ⚡ Otimização:
/// - Só recalcula quando lista de publicações REALMENTE muda
/// - Não rebuilda por loading state
/// - Não rebuilda por error state
/// - Lista imutável (growable: false)
final publicationMarkersProvider = Provider<List<Marker>>((ref) {
  // Observar apenas o valor final, não AsyncValue completo
  final publications = ref.watch(
    publicacoesDataProvider.select((asyncPubs) {
      if (!asyncPubs.hasValue) return <Publicacao>[];
      return asyncPubs.value!;
    }),
  );

  if (publications.isEmpty) {
    return const []; // Lista const imutável
  }

  // Criar markers uma única vez
  final markers = publications
      .map((pub) {
        return Marker(
          key: ValueKey('pub_${pub.id}'), // Key estável
          point: LatLng(pub.latitude, pub.longitude),
          width: 40,
          height: 40,
          child: _PublicationPin(publication: pub),
        );
      })
      .toList(growable: false); // IMPORTANTE: lista imutável

  return markers;
});

/// 🎯 PROVIDER DERIVADO: Markers de Ocorrências
///
/// Mesmas otimizações de publicationMarkersProvider
final occurrenceMarkersProvider =
    Provider.family<List<Marker>, void Function(Occurrence)>((ref, onTap) {
      final hidden = ref.watch(hiddenOccurrencesProvider);
      final hiddenCategories = ref.watch(hiddenOccurrenceCategoriesProvider);
      final occurrences = ref.watch(
        occurrencesListProvider.select((asyncOcc) {
          if (!asyncOcc.hasValue) return <Occurrence>[];
          return [
            for (final occurrence in asyncOcc.value!)
              if (!hidden.contains(occurrenceSourceId(occurrence.id)) &&
                  !occurrencePinHiddenByCategories(
                    category: occurrence.category,
                    categoriasJson: occurrence.categoriasJson,
                    hiddenCategories: hiddenCategories,
                  ))
                occurrence,
          ];
        }),
      );

      if (occurrences.isEmpty) {
        return const [];
      }

      final clientLabels =
          ref.watch(occurrenceAreaVisitadaClientLabelsProvider).valueOrNull ??
          const {};

      final projection = OccurrencePinGenerator.projectOccurrences(
        occurrences,
        clientNameById: clientLabels,
      );
      OccurrencePinGenerator.logProjectionDropCounts(
        invalidCount: projection.invalidCount,
        duplicateCount: projection.duplicateCount,
      );

      return OccurrencePinGenerator.buildMarkers(
        markerData: projection.markers,
        onPinTap: onTap,
      );
    });

/// Conta recomputações da montagem final dos pinos (próprios + vínculo).
@visibleForTesting
int debugVisibleOccurrenceMapMarkersComputeCount = 0;

/// Chave do family: [onTap] e o recorte [excludedMarkerId].
///
/// Em produção [onTap] é tear-off de método (`_handleOccurrencePinTap`).
/// Cada build cria outro tear-off, então `identical` nunca acerta o cache.
/// Em Dart, dois tear-offs do mesmo método na mesma instância são `==`.
/// Comparar `==` reusa o cache no rebuild do mesmo State e troca os pinos
/// quando o callback vem de outra instância.
class VisibleOccurrenceMapMarkersQuery {
  const VisibleOccurrenceMapMarkersQuery({
    required this.onTap,
    this.excludedMarkerId,
  });

  final void Function(Occurrence) onTap;
  final String? excludedMarkerId;

  @override
  bool operator ==(Object other) {
    return other is VisibleOccurrenceMapMarkersQuery &&
        onTap == other.onTap &&
        excludedMarkerId == other.excludedMarkerId;
  }

  @override
  int get hashCode => Object.hash(onTap, excludedMarkerId);
}

/// Pinos de ocorrência já filtrados: ocultos, categorias, cópia `_cache_`,
/// plantio coberto e [excludedMarkerId].
final visibleOccurrenceMapMarkersProvider = Provider.autoDispose
    .family<List<Marker>, VisibleOccurrenceMapMarkersQuery>((ref, query) {
      debugVisibleOccurrenceMapMarkersComputeCount++;
      final markers = ref.watch(occurrenceMarkersProvider(query.onTap));
      final hidden = ref.watch(hiddenOccurrencesProvider);
      final hiddenCategories = ref.watch(hiddenOccurrenceCategoriesProvider);
      final ownPlantioKeys = <String>{
        for (final occurrence
            in ref.watch(occurrencesListProvider).valueOrNull ??
                const <Occurrence>[])
          if (!hidden.contains(occurrenceSourceId(occurrence.id)))
            if (!occurrencePinHiddenByCategories(
              category: occurrence.category,
              categoriasJson: occurrence.categoriasJson,
              hiddenCategories: hiddenCategories,
            ))
              if (plantioHistoryKey(occurrence) != null)
                plantioHistoryKey(occurrence)!,
      };
      final linked = _linkedOccurrenceMarkers(
        clients:
            ref.watch(linkedConsultantMapClientsProvider).valueOrNull ??
            const [],
        alreadyShown: occurrencePinAlreadyShownKeys([
          for (final marker in markers)
            if (marker.key is ValueKey<String>)
              (marker.key! as ValueKey<String>).value,
        ]),
        coveredPlantioKeys: ownPlantioKeys,
        hidden: hidden,
        hiddenCategories: hiddenCategories,
        onTap: query.onTap,
      );
      final combined = [...markers, ...linked];
      return combined
          .where((marker) {
            final key = marker.key;
            if (key is! ValueKey<String>) return true;
            if (key.value == 'occ_${query.excludedMarkerId}') return false;
            return !hidden.contains(
              occurrenceSourceId(key.value.substring('occ_'.length)),
            );
          })
          .toList(growable: false);
    });

/// Ocorrência do vínculo para o pin. `cachedByUserId` sempre preenchido: o
/// detalhe e o relatório tratam o registro de outra conta como somente leitura.
Occurrence linkedOccurrenceForMap(
  ProducerLinkedOccurrence source, {
  required String clientId,
  required String viewerId,
}) {
  final row = OccurrenceRemoteMapper.fromRemote(
    {
      ...source.record,
      'id': source.id,
      'user_id': source.record['user_id'] ?? '',
      'client_id': clientId,
      'type': source.urgency ?? 'Info',
      'category': source.category,
      'description': source.description ?? source.title,
      'latitude': source.latitude,
      'longitude': source.longitude,
      'created_at': source.createdAt.toIso8601String(),
      'updated_at':
          source.record['updated_at'] ?? source.createdAt.toIso8601String(),
    },
    localId: source.id,
    cachedByUserId: viewerId.isEmpty ? 'vinculo' : viewerId,
  );
  final occurrence = Occurrence.fromMap(row);
  final fieldId = source.record['field_id']?.toString().trim() ?? '';
  if (fieldId.isEmpty) return occurrence;
  return occurrence.copyWith(fieldId: fieldId);
}

/// `occ_<id>` e `occ_<id>_cache_<user>` viram a mesma chave `occ_<id-fonte>`.
@visibleForTesting
Set<String> occurrencePinAlreadyShownKeys(Iterable<String> markerKeys) {
  const prefix = 'occ_';
  return {
    for (final key in markerKeys)
      '$prefix${occurrenceSourceId(key.startsWith(prefix) ? key.substring(prefix.length) : key)}',
  };
}

List<Marker> _linkedOccurrenceMarkers({
  required List<ProducerLinkedClient> clients,
  required Set<String> alreadyShown,
  required Set<String> coveredPlantioKeys,
  required Set<String> hidden,
  required Set<String> hiddenCategories,
  required void Function(Occurrence) onTap,
}) {
  final viewerId = LocalSessionIdentity.resolveUserId();
  final seen = <String>{};
  final occurrences = <Occurrence>[];
  for (final client in clients) {
    if (!client.link.share.occurrences) continue;
    for (final occurrence in client.occurrences) {
      if (!occurrence.hasLocation || !seen.add(occurrence.id)) continue;
      if (alreadyShown.contains('occ_${occurrenceSourceId(occurrence.id)}')) {
        continue;
      }
      if (hidden.contains(occurrenceSourceId(occurrence.id))) continue;
      final mapped = linkedOccurrenceForMap(
        occurrence,
        clientId: client.link.clientId,
        viewerId: viewerId,
      );
      if (occurrencePinHiddenByCategories(
        category: mapped.category,
        categoriasJson: mapped.categoriasJson,
        hiddenCategories: hiddenCategories,
      )) {
        continue;
      }
      occurrences.add(mapped);
    }
  }
  if (occurrences.isEmpty) return const [];
  final fields = <FieldSummary>[
    for (final client in clients)
      for (final farm in client.farms)
        for (final field in farm.fields)
          FieldSummary(
            id: field.id,
            name: field.name,
            farmId: farm.id,
            areaHa: field.areaHa,
            geometry: field.geometryJson,
            clientId: client.link.clientId,
          ),
  ];
  final enriched = enrichPlantioFieldIds(occurrences, fields);
  final projection = OccurrencePinGenerator.projectOccurrences([
    for (final occurrence in enriched)
      if (!coveredPlantioKeys.contains(plantioHistoryKey(occurrence)))
        occurrence,
  ]);
  return OccurrencePinGenerator.buildMarkers(
    markerData: projection.markers,
    onPinTap: onTap,
  );
}

/// 🎯 PROVIDER DERIVADO: Markers de Publicações Locais
///
/// Para lista local (não AsyncValue)
final localPublicationMarkersProvider =
    Provider.family<List<Marker>, List<Publicacao>>((ref, localPubs) {
      if (localPubs.isEmpty) {
        return const [];
      }

      final markers = localPubs
          .map((pub) {
            return Marker(
              key: ValueKey('local_pub_${pub.id}'),
              point: LatLng(pub.latitude, pub.longitude),
              width: 40,
              height: 40,
              child: _PublicationPin(publication: pub),
            );
          })
          .toList(growable: false);

      return markers;
    });

/// Widget Pin de Publicação (leve e stateless)
class _PublicationPin extends StatelessWidget {
  final Publicacao publication;

  const _PublicationPin({required this.publication});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.green,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(SFIcons.article, color: Colors.white, size: 20),
    );
  }
}
