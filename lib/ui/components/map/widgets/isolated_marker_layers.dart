import 'package:flutter/material.dart';
import '../../../../core/widgets/map/floating_map_pin.dart';
import 'package:soloforte_app/core/state/hidden_occurrence_categories_state.dart';
import 'package:soloforte_app/core/state/hidden_occurrences_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/contracts/i_occurrence_access_reader_provider.dart';
import '../../../../core/services/sync_orchestrator.dart';
import '../../../../modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/session/user_role.dart';
import '../../../../core/state/map_ndvi_overlay.dart';
import '../../../../core/state/map_state.dart';
import '../../../../core/state/map_ui_providers.dart';
import '../../../../core/state/story_chrome_state.dart';
import '../../../../core/domain/publicacao.dart';
import '../../../../modules/consultoria/occurrences/data/occurrence_sync_service.dart';
import '../../../../modules/consultoria/occurrences/domain/occurrence.dart';
import '../../../../modules/consultoria/occurrences/domain/occurrence_plantio_history.dart';
import '../../../../core/contracts/i_field_lookup.dart';
import '../../../../modules/dashboard/providers/location_providers.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../../../modules/marketing/domain/entities/marketing_case.dart';
import '../../../../modules/marketing/domain/marketing_case_visibility.dart';
import '../../../../modules/marketing/domain/marketing_map_pin_dedup.dart';
import '../../../../modules/marketing/domain/marketing_visibility_policy.dart';
import '../../../../modules/marketing/presentation/providers/marketing_providers.dart';
import '../../../../modules/marketing/presentation/widgets/marketing_case_marker.dart';
import '../../../../modules/marketing/presentation/widgets/marketing_case_sheet.dart';
import '../../../../modules/marketing/presentation/widgets/marketing_sem_metal_pin.dart';
import '../../../../modules/settings/presentation/providers/user_profile_provider.dart';
import '../../../../modules/produtor/data/producer_link_models.dart';
import '../../../screens/map/layers/linked_consultant_field_layer.dart';
import '../occurrence_category_map_filter.dart';
import '../occurrence_pins.dart';
import '../providers/marker_providers.dart';

/// 🔒 WIDGET 100% ISOLADO: Markers de Publicações
///
/// Otimizações:
/// ✅ Observa SOMENTE publicationMarkersProvider
/// ✅ Não rebuilda por GPS movement
/// ✅ Não rebuilda por zoom
/// ✅ Não rebuilda por pan
/// ✅ Não rebuilda por loading/error state
/// ✅ Markers pré-calculados no provider
/// ✅ Lista imutável
class IsolatedPublicationMarkersLayer extends ConsumerWidget {
  const IsolatedPublicationMarkersLayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 🎯 OBSERVA SOMENTE markers finais (não publicacoesDataProvider inteiro)
    final markers = ref.watch(publicationMarkersProvider);

    // Se showMarkers = false, não renderizar
    final showMarkers = ref.watch(showMarkersProvider);
    if (!showMarkers) {
      return const SizedBox.shrink();
    }

    // Markers já vêm prontos, apenas renderizar
    return MarkerLayer(markers: markers);
  }
}

/// 🔒 WIDGET 100% ISOLADO: Markers de Ocorrências
///
/// Mesmas otimizações de IsolatedPublicationMarkersLayer.
class IsolatedOccurrenceMarkersLayer extends ConsumerWidget {
  final void Function(Occurrence) onOccurrenceTap;
  final String? excludedMarkerId;

  const IsolatedOccurrenceMarkersLayer({
    super.key,
    required this.onOccurrenceTap,
    this.excludedMarkerId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(syncOrchestratorProvider, (previous, next) {
      if (previous?.isSyncing == true && !next.isSyncing) {
        ref.invalidate(authorizedClientIdsProvider);
        ref.invalidate(occurrenceShareClientIdsProvider);
        ref.invalidate(occurrencesListProvider);
        ref.invalidate(linkedConsultantMapClientsProvider);
      }
    });
    // 🎯 OBSERVA SOMENTE markers finais
    final markers = ref.watch(occurrenceMarkersProvider(onOccurrenceTap));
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
          ref.watch(linkedConsultantMapClientsProvider).valueOrNull ?? const [],
      alreadyShown: occurrencePinAlreadyShownKeys([
        for (final marker in markers)
          if (marker.key is ValueKey<String>)
            (marker.key! as ValueKey<String>).value,
      ]),
      coveredPlantioKeys: ownPlantioKeys,
      hidden: hidden,
      hiddenCategories: hiddenCategories,
      onTap: onOccurrenceTap,
    );
    final combined = [...markers, ...linked];
    final filtered = combined
        .where((marker) {
          final key = marker.key;
          if (key is! ValueKey<String>) return true;
          if (key.value == 'occ_$excludedMarkerId') return false;
          return !hidden.contains(
            occurrenceSourceId(key.value.substring('occ_'.length)),
          );
        })
        .toList(growable: false);

    final showMarkers = ref.watch(showMarkersProvider);
    if (!showMarkers) {
      return const SizedBox.shrink();
    }

    if (filtered.isEmpty) return const SizedBox.shrink();

    return MarkerLayer(markers: filtered);
  }
}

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

/// 🔒 WIDGET 100% ISOLADO: Markers de Publicações Locais
///
/// Para uso com estado local (ex: _publicacoes em PrivateMapScreen)
class IsolatedLocalPublicationMarkersLayer extends ConsumerWidget {
  final List<Publicacao> localPublications;

  const IsolatedLocalPublicationMarkersLayer({
    super.key,
    required this.localPublications,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Criar lista de markers via provider
    final markers = ref.watch(
      localPublicationMarkersProvider(localPublications),
    );

    final showMarkers = ref.watch(showMarkersProvider);
    if (!showMarkers) {
      return const SizedBox.shrink();
    }

    return MarkerLayer(markers: markers);
  }
}

/// 🔒 WIDGET 100% ISOLADO: Markers de Marketing Cases
///
/// Sprint 8 — Performance: elimina duplo ref.watch(marketingCasesProvider)
/// no build() do PrivateMapScreen (~420 linhas).
///
/// Visibilidade por zoom:
///   Ouro   → zoom ≥ MarketingCaseMarker.minZoomForTier(ouro)
///   Prata  → zoom ≥ MarketingCaseMarker.minZoomForTier(prata)
///   Bronze → zoom ≥ MarketingCaseMarker.minZoomForTier(bronze)
///   Sem metal (`liberadoEm` nulo, só o autor) → visível em qualquer zoom
///
/// Tamanho: compacto abaixo de [MarketingCaseMarker.readingZoom];
/// cartão de leitura (nome e resultado maiores) a partir desse zoom.
///
/// Ocultação automática enquanto [mapNdviOverlayFieldIdProvider] estiver ativo
/// (overlay NDVI no talhão) e enquanto [DrawingController.suppressesMapContextTaps]
/// (desenho ocupa o mapa), sem alterar a preferência [showMarketingCasesProvider].
///
/// Otimizações:
/// ✅ Observa [showMarketingCasesProvider] para ligar ou ocultar
/// ✅ Observa [publishedCasesProvider] (published + gate de plano)
/// ✅ Não rebuilda o mapa inteiro quando cases mudam
/// ✅ Filtra e ordena dentro do widget isolado
/// ✅ Rebuild apenas se a lista filtrada mudar
class IsolatedMarketingMarkersLayer extends ConsumerStatefulWidget {
  final String? excludedMarkerId;

  const IsolatedMarketingMarkersLayer({super.key, this.excludedMarkerId});

  @override
  ConsumerState<IsolatedMarketingMarkersLayer> createState() =>
      _IsolatedMarketingMarkersLayerState();
}

class _IsolatedMarketingMarkersLayerState
    extends ConsumerState<IsolatedMarketingMarkersLayer> {
  /// Lido só na criação: o mapa que está saindo para a story não reabre nada,
  /// apenas o mapa recriado na volta.
  String? _sheetDaStory;

  @override
  void initState() {
    super.initState();
    _sheetDaStory = ref.read(storyReturnCaseIdProvider);
  }

  /// Volta da story: reabre o sheet do case assim que a lista o tiver.
  void _reabrirSheetDaStory() {
    final id = _sheetDaStory;
    if (id == null) return;
    final mCase = ref
        .watch(publishedCasesProvider)
        .where((c) => c.id == id)
        .firstOrNull;
    if (mCase == null) return;
    _sheetDaStory = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(storyReturnCaseIdProvider.notifier).state = null;
      MarketingCaseSheet.show(context, mCase, allowPinCorrection: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    _reabrirSheetDaStory();

    final showCases = ref.watch(showMarketingCasesProvider);
    if (!showCases) return const SizedBox.shrink();

    final ndviFieldId = ref.watch(mapNdviOverlayFieldIdProvider);
    if (ndviFieldId != null) return const SizedBox.shrink();

    final hideForDrawing = ref.watch(
      drawingControllerProvider.select((c) => c.suppressesMapContextTaps),
    );
    if (hideForDrawing) return const SizedBox.shrink();

    // Zoom: snapshot throttled quando disponível; fallback live até onMapReady.
    final snapshotZoom = ref.watch(
      mapCameraSnapshotProvider.select((s) => s?.zoom),
    );
    final currentZoom = snapshotZoom ?? MapCamera.maybeOf(context)?.zoom ?? 0.0;
    final role = ref.watch(currentUserRoleProvider);
    final isProdutor = role.isProdutor;
    final currentUserId = LocalSessionIdentity.resolveUserId();
    final authorized = isProdutor
        ? (ref.watch(authorizedClientIdsProvider).valueOrNull ??
              const <String>{})
        : const <String>{};

    final publishedCases = ref
        .watch(publishedCasesProvider)
        .where(
          (c) =>
              widget.excludedMarkerId == null ||
              c.id != widget.excludedMarkerId,
        )
        .where((c) {
          if (MarketingVisibilityPolicy.somenteAutorNoMapa(c, currentUserId)) {
            final owner = c.ownerUserId;
            return owner != null && owner.isNotEmpty && owner == currentUserId;
          }
          return true;
        })
        .toList(growable: false);

    final cases =
        (isProdutor
                ? publishedCases.where(
                    (c) => MarketingCaseVisibility.isVisibleOnMapForProducer(
                      marketingCase: c,
                      currentUserId: currentUserId,
                      authorizedClientIds: authorized,
                    ),
                  )
                : publishedCases.where(
                    (c) => MarketingCaseVisibility.isVisibleOnMapForConsultant(
                      marketingCase: c,
                      currentUserId: currentUserId,
                    ),
                  ))
            .toList();

    final deduped = deduplicateHighestMetalPerGroup(cases)
      ..sort((a, b) => b.visibilidade.index.compareTo(a.visibilidade.index));

    // Sem metal: o autor já passou no filtro; não aplica o piso do bronze técnico.
    final visibleCases = deduped
        .where((c) {
          if (c.liberadoEm == null) return true;
          final tier = c.visibilidade;
          return MarketingCaseMarker.isVisibleAtZoom(tier, currentZoom);
        })
        .toList(growable: false);

    if (visibleCases.isEmpty) return const SizedBox.shrink();

    // rotate: true — pin permanece vertical se a câmera rotacionar.
    // alignment topCenter — widget acima do ponto; ponteiro na base aponta
    // para a coordenada (flutter_map 7: topCenter = acima do ponto).
    return ValueListenableBuilder<int>(
      valueListenable: MarketingCaseMarker.aspectRevision,
      builder: (_, __, ___) {
        return MarkerLayer(
          rotate: true,
          markers: visibleCases
              .map(
                (mCase) => _marketingMarker(
                  context: context,
                  mCase: mCase,
                  currentZoom: currentZoom,
                ),
              )
              .toList(growable: false),
        );
      },
    );
  }

  Marker _marketingMarker({
    required BuildContext context,
    required MarketingCase mCase,
    required double currentZoom,
  }) {
    final semMetal = mCase.liberadoEm == null;
    if (semMetal) {
      return Marker(
        key: ValueKey('mkt_${mCase.id}'),
        point: LatLng(mCase.lat, mCase.lng),
        width: MarketingSemMetalPin.size,
        height: FloatingMapPin.heightFor(MarketingSemMetalPin.size),
        alignment: FloatingMapPin.alignmentFor(
          FloatingMapPin.heightFor(MarketingSemMetalPin.size),
        ),
        child: FloatingMapPin(
          bodyHeight: MarketingSemMetalPin.size,
          seed: LatLng(mCase.lat, mCase.lng),
          child: MarketingSemMetalPin(
            tipo: mCase.tipo,
            onTap: () {
              HapticFeedback.lightImpact();
              MarketingCaseSheet.show(context, mCase, allowPinCorrection: true);
            },
          ),
        ),
      );
    }
    final bodyHeight =
        MarketingCaseMarker.pinHeight(
          mCase.visibilidade,
          zoom: currentZoom,
          aspect: MarketingCaseMarker.cachedAspect(
            MarketingCaseMarker.primaryPhotoUrl(mCase),
          ),
        ) +
        MarketingCaseMarker.pointerHeight;
    final height = FloatingMapPin.heightFor(bodyHeight);
    return Marker(
      key: ValueKey('mkt_${mCase.id}'),
      point: LatLng(mCase.lat, mCase.lng),
      width: MarketingCaseMarker.pinWidth(
        mCase.visibilidade,
        zoom: currentZoom,
      ),
      height: height,
      alignment: FloatingMapPin.alignmentFor(height),
      child: FloatingMapPin(
        bodyHeight: bodyHeight,
        seed: LatLng(mCase.lat, mCase.lng),
        child: MarketingCaseMarker(
          marketingCase: mCase,
          zoom: currentZoom,
          onTap: () {
            HapticFeedback.lightImpact();
            MarketingCaseSheet.show(context, mCase, allowPinCorrection: true);
          },
        ),
      ),
    );
  }
}

/// 🔒 WIDGET 100% ISOLADO: Layer de Localização GPS
///
/// Única layer que DEVE rebuildar com GPS movement
///
/// Arquitetura:
/// LocationService → liveMarkerLocationProvider → IsolatedUserLocationLayer
///
/// Performance:
/// - Observa SOMENTE liveMarkerLocationProvider (stream filtrado)
/// - Campo parado: 0 rebuilds
/// - Movimento <5m: 0 rebuilds
/// - Movimento >5m: 1 rebuild (somente este widget)
///
/// Garantias:
/// ✅ Não rebuilda MapRoot
/// ✅ Não rebuilda outras MarkerLayers
/// ✅ Não rebuilda PolygonLayers
/// ✅ Stream real do sistema (não polling)
class IsolatedUserLocationLayer extends ConsumerWidget {
  const IsolatedUserLocationLayer({super.key});

  Widget _buildLocationMarker({required double accuracy}) {
    const baseBlue = Color(0xFF2196F3);
    final ringSize = (48 + (accuracy / 12)).clamp(48, 64).toDouble();

    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: ringSize,
          height: ringSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: baseBlue.withValues(alpha: 0.15),
            border: Border.all(
              color: baseBlue.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
        ),
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: baseBlue.withValues(alpha: 0.4),
                blurRadius: 8,
                spreadRadius: 2,
              ),
            ],
          ),
        ),
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: baseBlue,
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 🎯 OBSERVA liveMarkerLocationProvider (precisão filtrada para o ponto azul)
    final locationAsync = ref.watch(liveMarkerLocationProvider);

    return locationAsync.when(
      data: (userFix) {
        return MarkerLayer(
          rotate: true,
          markers: [
            Marker(
              key: const ValueKey('user_location'),
              point: userFix.position,
              width: 64,
              height: 64,
              child: _buildLocationMarker(accuracy: userFix.effectiveAccuracyM),
            ),
          ],
        );
      },
      loading: () {
        // Aguardando primeiro emit do stream
        return const SizedBox.shrink();
      },
      error: (error, stack) {
        // Stream emitiu erro (GPS desabilitado, permissão negada, etc)
        return const SizedBox.shrink();
      },
    );
  }
}
