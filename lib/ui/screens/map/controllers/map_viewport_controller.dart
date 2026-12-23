// ADR-030 F6 — Controlador extraído de private_map_screen.dart (B2)
// Lógica de viewport inicial do mapa.
// Migrada linha a linha de _applyInitialViewport() — sem simplificação.
// Determinístico. Idempotente. Sem race loops.

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/state/map_ui_providers.dart';
import '../../../../modules/consultoria/clients/domain/agronomic_models.dart';
import '../../../../modules/consultoria/clients/presentation/providers/field_providers.dart';
import '../../../../modules/consultoria/services/talhao_map_adapter.dart';
import '../../../../modules/produtor/data/linked_consultant_geometry.dart';
import '../../../../modules/produtor/data/producer_link_models.dart';
import '../../../../modules/produtor/data/producer_link_repository.dart';
import '../../../../modules/produtor/data/producer_property_repository.dart';
import '../../../components/map/widgets/producer_map_context_card.dart';
import '../handlers/visit_check_in_map_focus.dart';
import '../providers/map_session_camera_provider.dart';
import '../../../../modules/dashboard/domain/location_state.dart';
import '../../../../modules/dashboard/providers/location_providers.dart';
import '../../../../modules/dashboard/services/location_service.dart';
import '../../../../modules/drawing/domain/models/drawing_models.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';

/// Produtor com papel conhecido encaixa nos talhões. Sem usuário, o mapa
/// segue o GPS — e, se o fix não chega, as coordenadas já salvas da fazenda.
@visibleForTesting
bool viewportUsesProducerStrategy(User? user) {
  return user?.userMetadata?['role'] == 'produtor';
}

/// A fazenda própria do produtor manda na câmera. Sem polígono local,
/// o mapa abre nos talhões que o consultor liberou.
@visibleForTesting
List<LatLng> producerCameraPoints({
  required List<LatLng> ownPoints,
  required List<LatLng> linkedPoints,
}) {
  if (ownPoints.isNotEmpty) return ownPoints;
  return linkedPoints;
}

/// Pontos do polígono já persistido em `fields.bordadura_geo`.
List<LatLng> polygonPointsFromFields(List<Talhao>? fields) {
  if (fields == null) return const [];
  final points = <LatLng>[];
  for (final field in fields) {
    points.addAll(TalhaoMapAdapter.boundsSamplePoints(field));
  }
  return points;
}

/// Polígonos e multipolígonos ativos já em memória — o que o mapa desenha.
List<LatLng> polygonPointsFromDrawings(Iterable<DrawingFeature> features) {
  final points = <LatLng>[];
  for (final feature in features) {
    if (!feature.properties.ativo) continue;
    final geometry = feature.geometry;
    if (geometry is DrawingPolygon) {
      for (final ring in geometry.coordinates) {
        points.addAll(ring.map((point) => LatLng(point[1], point[0])));
      }
    } else if (geometry is DrawingMultiPolygon) {
      for (final polygon in geometry.coordinates) {
        for (final ring in polygon) {
          points.addAll(ring.map((point) => LatLng(point[1], point[0])));
        }
      }
    }
  }
  return points;
}

/// GPS bloqueado ou serviço de localização desligado.
@visibleForTesting
bool locationBlocksGpsFix(LocationState state) {
  return state == LocationState.permissionDenied ||
      state == LocationState.serviceDisabled;
}

enum OfflineCameraChoice { storedFarm, gps, wait }

enum DeniedGpsCameraChoice { farm, drawings, wait, abort }

/// Sem GPS: fazenda primeiro; se os fields ainda carregam, espera.
/// Fields vazios usam os desenhos. Só aborta quando fields e desenhos
/// já assentaram e não há ponto algum.
@visibleForTesting
DeniedGpsCameraChoice resolveDeniedGpsCamera({
  required bool hasFarmPoints,
  required bool fieldsLoading,
  required bool hasDrawingPoints,
  required bool drawingsSettled,
}) {
  if (hasFarmPoints) return DeniedGpsCameraChoice.farm;
  if (fieldsLoading) return DeniedGpsCameraChoice.wait;
  if (hasDrawingPoints) return DeniedGpsCameraChoice.drawings;
  if (!drawingsSettled) return DeniedGpsCameraChoice.wait;
  return DeniedGpsCameraChoice.abort;
}

/// Produtor abre na fazenda salva. Sem fix GNSS, a fazenda do produtor
/// ainda é a coordenada — o GPS só entra quando não há polígono local.
@visibleForTesting
OfflineCameraChoice resolveOfflineCamera({
  required bool isProducer,
  required bool hasStoredFarmPoints,
  required bool fieldsLoading,
  required bool gpsFixAvailable,
  bool producerPropertyLoading = false,
}) {
  if (isProducer && producerPropertyLoading) {
    return OfflineCameraChoice.wait;
  }
  if (isProducer && hasStoredFarmPoints) {
    return OfflineCameraChoice.storedFarm;
  }
  if (isProducer && fieldsLoading) return OfflineCameraChoice.wait;
  if (gpsFixAvailable) return OfflineCameraChoice.gps;
  if (hasStoredFarmPoints) return OfflineCameraChoice.storedFarm;
  if (fieldsLoading) return OfflineCameraChoice.wait;
  return OfflineCameraChoice.gps;
}

/// GPS que chega depois do foco do talhão (ou de intent explícito) não move.
@visibleForTesting
bool shouldCommitGpsMove({
  required InitialViewportState viewport,
  required bool explicitCameraIntent,
}) {
  if (explicitCameraIntent) return false;
  return viewport != InitialViewportState.applied &&
      viewport != InitialViewportState.aborted;
}

/// Aborto cedo demais no default de São Paulo ainda pode enquadrar a fazenda
/// quando fields/desenhos chegam. Pan, intent e restore de sessão ganham.
@visibleForTesting
bool shouldRecoverAbortedInitialViewport({
  required InitialViewportState viewport,
  required bool cameraStillAtDefault,
  required bool explicitCameraIntent,
  required bool restoredThisBoot,
}) {
  if (viewport != InitialViewportState.aborted) return false;
  if (explicitCameraIntent || restoredThisBoot) return false;
  return cameraStillAtDefault;
}

/// Listener reaplica viewport enquanto não applied; aborted só recupera
/// se a câmera continua no default e ninguém mexeu no mapa.
/// Pan em waitingForData também impede o reapply.
bool shouldReapplyInitialViewport({
  required InitialViewportState viewport,
  required bool mapReady,
  required bool cameraStillAtDefault,
  required bool explicitCameraIntent,
  required bool restoredThisBoot,
}) {
  if (!mapReady) return false;
  if (explicitCameraIntent || restoredThisBoot) return false;
  if (!cameraStillAtDefault) return false;
  if (viewport == InitialViewportState.applied) return false;
  if (viewport == InitialViewportState.aborted) {
    return shouldRecoverAbortedInitialViewport(
      viewport: viewport,
      cameraStillAtDefault: cameraStillAtDefault,
      explicitCameraIntent: explicitCameraIntent,
      restoredThisBoot: restoredThisBoot,
    );
  }
  return true;
}

/// Notify de desenho só reaplica quando o polígono aparece.
bool shouldReapplyOnDrawingFeaturesChange({
  required bool previousHadPolygonPoints,
  required bool nextHadPolygonPoints,
}) {
  return !previousHadPolygonPoints && nextHadPolygonPoints;
}

/// Fields só reaplicam na transição de loading para dado assentado.
bool shouldReapplyOnFieldsChange({
  required bool previousLoading,
  required bool nextSettled,
}) {
  return previousLoading && nextSettled;
}

/// Listen de desenho ainda sem polígono, com fields vazios já assentados,
/// encerra a espera **sem GPS**. Com fix disponível o apply segue em
/// `waitingForData` até `getCurrentPosition()`. Listen seguinte com a mesma
/// ausência não reabre apply.
bool shouldAbortAfterEmptyDrawingListen({
  required bool gpsLocationBlocked,
  required bool nextHadPolygonPoints,
  required bool fieldsSettledEmpty,
  required InitialViewportState viewport,
  required bool cameraStillAtDefault,
  required bool explicitCameraIntent,
  required bool restoredThisBoot,
}) {
  if (!gpsLocationBlocked) return false;
  if (nextHadPolygonPoints) return false;
  if (!fieldsSettledEmpty) return false;
  if (!cameraStillAtDefault) return false;
  if (explicitCameraIntent || restoredThisBoot) return false;
  return viewport == InitialViewportState.waitingForData ||
      viewport == InitialViewportState.waitingForMap ||
      viewport == InitialViewportState.idle;
}

/// Movimento automático só vale no default de São Paulo.
bool shouldCommitAutomaticCameraMove({
  required bool cameraStillAtDefault,
  required bool explicitCameraIntent,
}) {
  if (explicitCameraIntent) return false;
  return cameraStillAtDefault;
}

/// Alinha filtros do mapa com a fazenda do produtor (mesma regra do context card).
@visibleForTesting
void syncProducerMapFarmSelection(
  WidgetRef ref,
  List<ProducerOwnFarm> farms,
  String? selectedFarmId,
) {
  if (farms.isEmpty) return;
  final selectedExists = farms.any((farm) => farm.id == selectedFarmId);
  if (selectedFarmId != null && selectedExists) {
    ref.read(selectedFarmIdProvider.notifier).state = selectedFarmId;
    return;
  }

  final farm = farms.first;
  final fieldId = farm.sharedByConsultant && farm.fields.isNotEmpty
      ? farm.fields.first.id
      : null;
  ref.read(producerMapSelectedFarmIdProvider.notifier).state = farm.id;
  ref.read(producerMapSelectedFieldIdProvider.notifier).state = fieldId;
  ref.read(selectedFarmIdProvider.notifier).state = farm.id;
  ref.read(selectedTalhaoIdProvider.notifier).state = fieldId;
}

class MapViewportController {
  MapViewportController._();

  static bool _applyInFlight = false;
  static bool _deniedGpsEmptyDrawingsObserved = false;

  /// Um voo de apply por vez. O segundo pedido sai sem efeito.
  @visibleForTesting
  static bool beginInitialViewportApply() {
    if (_applyInFlight) return false;
    _applyInFlight = true;
    return true;
  }

  @visibleForTesting
  static void endInitialViewportApply() {
    _applyInFlight = false;
  }

  @visibleForTesting
  static void resetInitialViewportApplyGate() {
    _applyInFlight = false;
    _deniedGpsEmptyDrawingsObserved = false;
  }

  /// Aplica o viewport inicial do mapa.
  ///
  /// Estratégia A (produtor): encaixa câmera nos bounds dos talhões.
  /// Estratégia B (consumidor): move câmera para posição GPS e, sem fix,
  /// usa o polígono da fazenda já salvo no aparelho.
  ///
  /// Requer [isMapReady] e [isMounted] como guards de ciclo de vida,
  /// pois o método é assíncrono e pode executar após dispose.
  static Future<void> apply({
    required WidgetRef ref,
    required MapController mapController,
    required bool isMapReady,
    required bool isMounted,
  }) async {
    if (!isMounted) return;
    if (!beginInitialViewportApply()) return;

    try {
      await _applyBody(
        ref: ref,
        mapController: mapController,
        isMapReady: isMapReady,
        isMounted: isMounted,
      );
    } finally {
      endInitialViewportApply();
    }
  }

  static Future<void> _applyBody({
    required WidgetRef ref,
    required MapController mapController,
    required bool isMapReady,
    required bool isMounted,
  }) async {
    if (!isMounted) return;

    if (shouldSkipInitialViewportForSessionRestore(
      restoredThisBoot: ref
          .read(mapSessionCameraBootStateProvider)
          .restoredThisBoot,
    )) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.applied;
      return;
    }

    if (ref.read(explicitMapCameraIntentProvider).armed) return;

    final vp = ref.read(viewportStateProvider);
    if (vp == InitialViewportState.idle) {
      _deniedGpsEmptyDrawingsObserved = false;
    }
    if (vp == InitialViewportState.applied) {
      return;
    }
    if (vp == InitialViewportState.aborted) {
      if (!shouldRecoverAbortedInitialViewport(
        viewport: vp,
        cameraStillAtDefault: _cameraStillAtPrivateMapDefault(mapController),
        explicitCameraIntent: false,
        restoredThisBoot: false,
      )) {
        return;
      }
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForData;
    }

    if (!isMapReady) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForMap;
      return;
    }

    if (_yieldIfUserMovedCamera(
      ref: ref,
      mapController: mapController,
      isMounted: isMounted,
    )) {
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    final isProducer = viewportUsesProducerStrategy(user);

    var producerPropertyLoading = false;
    if (isProducer) {
      final dashboardAsync = ref.read(producerPropertyDashboardProvider);
      producerPropertyLoading = dashboardAsync.isLoading;
      if (dashboardAsync.isLoading) {
        ref.read(viewportStateProvider.notifier).state =
            InitialViewportState.waitingForData;
        return;
      }
      if (dashboardAsync.hasValue) {
        final dashboard = dashboardAsync.value!;
        final farms = producerFarmsForProducer(
          own: dashboard.ownProperty,
          linkedClients: dashboard.linkedClients,
        );
        syncProducerMapFarmSelection(
          ref,
          farms,
          ref.read(producerMapSelectedFarmIdProvider),
        );
        if (farms.isNotEmpty) {
          final farmId = ref.read(selectedFarmIdProvider);
          final farm =
              farms.where((item) => item.id == farmId).firstOrNull ??
              farms.first;
          final focusPoints = await resolveVisitCheckInMapFocusPoints(
            ref: ref,
            clientId: farm.sourceClientId ?? dashboard.ownProperty.clientId,
            farmId: farm.id,
            talhaoId: null,
          );
          if (!isMounted) return;
          if (ref.read(explicitMapCameraIntentProvider).armed) return;
          final vpFocus = ref.read(viewportStateProvider);
          if (vpFocus == InitialViewportState.applied ||
              vpFocus == InitialViewportState.aborted) {
            return;
          }
          if (_yieldIfUserMovedCamera(
            ref: ref,
            mapController: mapController,
            isMounted: isMounted,
          )) {
            return;
          }
          if (focusPoints.isNotEmpty &&
              fitVisitFocusPointsOnMap(mapController, focusPoints)) {
            ref.read(viewportStateProvider.notifier).state =
                InitialViewportState.applied;
            return;
          }
        }
      }
    }

    AsyncValue<List<Talhao>> fieldsState;
    final gpsBlocked = locationBlocksGpsFix(ref.read(locationStateProvider));
    if (isProducer || gpsBlocked) {
      try {
        final fields = await ref.read(mapFieldsProvider.future);
        if (!isMounted) return;
        fieldsState = AsyncData(fields);
      } catch (error, stackTrace) {
        fieldsState = AsyncError(error, stackTrace);
      }
    } else {
      fieldsState = ref.read(mapFieldsProvider);
    }

    if (_yieldIfUserMovedCamera(
      ref: ref,
      mapController: mapController,
      isMounted: isMounted,
    )) {
      return;
    }

    var farmPoints = polygonPointsFromFields(fieldsState.valueOrNull);
    if (farmPoints.isEmpty && !fieldsState.isLoading) {
      farmPoints = await _linkedConsultantCameraPoints(
        ref: ref,
        isMounted: isMounted,
        ownPoints: farmPoints,
      );
      if (!isMounted) return;
      final vpAfterLink = ref.read(viewportStateProvider);
      if (vpAfterLink == InitialViewportState.applied ||
          vpAfterLink == InitialViewportState.aborted) {
        return;
      }
      if (ref.read(explicitMapCameraIntentProvider).armed) return;
      if (_yieldIfUserMovedCamera(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
      )) {
        return;
      }
    }

    if (locationBlocksGpsFix(ref.read(locationStateProvider))) {
      await _applyDeniedGpsViewport(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
        farmPoints: farmPoints,
        fieldsLoading: fieldsState.isLoading,
      );
      return;
    }

    final choice = resolveOfflineCamera(
      isProducer: isProducer,
      hasStoredFarmPoints: farmPoints.isNotEmpty,
      fieldsLoading: fieldsState.isLoading,
      gpsFixAvailable: !isProducer || !producerPropertyLoading,
      producerPropertyLoading: producerPropertyLoading,
    );

    if (choice == OfflineCameraChoice.storedFarm) {
      if (_fitFarmPoints(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
        points: farmPoints,
      )) {
        return;
      }
    }

    if (choice == OfflineCameraChoice.wait) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForData;
      return;
    }

    await _applyGpsViewport(
      ref: ref,
      mapController: mapController,
      isMounted: isMounted,
      farmPoints: farmPoints,
      fieldsLoading: fieldsState.isLoading,
    );
  }

  static Future<List<LatLng>> _linkedConsultantCameraPoints({
    required WidgetRef ref,
    required bool isMounted,
    required List<LatLng> ownPoints,
  }) async {
    try {
      final linked = await ref
          .read(producerLinkRepositoryProvider)
          .loadLinkedConsultantData();
      if (!isMounted) return ownPoints;
      return producerCameraPoints(
        ownPoints: ownPoints,
        linkedPoints: focusPointsForLinkedClients(linked),
      );
    } catch (_) {
      return ownPoints;
    }
  }

  static bool _cameraStillAtPrivateMapDefault(MapController mapController) {
    try {
      final camera = mapController.camera;
      return isDefaultPrivateMapCamera(camera.center, camera.zoom);
    } catch (_) {
      return false;
    }
  }

  static bool _viewportApplyStillAllowed({
    required WidgetRef ref,
    required bool isMounted,
  }) {
    if (!isMounted) return false;
    if (ref.read(explicitMapCameraIntentProvider).armed) return false;
    final vp = ref.read(viewportStateProvider);
    return vp != InitialViewportState.applied &&
        vp != InitialViewportState.aborted;
  }

  /// Pan do usuário encerra o viewport automático sem puxar a câmera de volta.
  static bool _yieldIfUserMovedCamera({
    required WidgetRef ref,
    required MapController mapController,
    required bool isMounted,
  }) {
    if (!isMounted) return true;
    if (shouldCommitAutomaticCameraMove(
      cameraStillAtDefault: _cameraStillAtPrivateMapDefault(mapController),
      explicitCameraIntent: ref.read(explicitMapCameraIntentProvider).armed,
    )) {
      return false;
    }
    if (ref.read(explicitMapCameraIntentProvider).armed) return true;
    ref.read(viewportStateProvider.notifier).state =
        InitialViewportState.applied;
    return true;
  }

  /// Sem GPS: espera fields, enquadra fazenda ou desenhos, aborta só no vazio.
  static Future<void> _applyDeniedGpsViewport({
    required WidgetRef ref,
    required MapController mapController,
    required bool isMounted,
    required List<LatLng> farmPoints,
    required bool fieldsLoading,
  }) async {
    if (!_viewportApplyStillAllowed(ref: ref, isMounted: isMounted)) return;
    if (_yieldIfUserMovedCamera(
      ref: ref,
      mapController: mapController,
      isMounted: isMounted,
    )) {
      return;
    }

    var drawingPoints = const <LatLng>[];
    var drawingsSettled = false;
    if (farmPoints.isEmpty && !fieldsLoading) {
      drawingPoints = polygonPointsFromDrawings(
        ref.read(drawingControllerProvider).features,
      );
      if (drawingPoints.isNotEmpty) {
        drawingsSettled = true;
      } else if (_deniedGpsEmptyDrawingsObserved) {
        drawingsSettled = true;
      } else {
        _deniedGpsEmptyDrawingsObserved = true;
        drawingsSettled = false;
      }
    }

    final choice = resolveDeniedGpsCamera(
      hasFarmPoints: farmPoints.isNotEmpty,
      fieldsLoading: fieldsLoading,
      hasDrawingPoints: drawingPoints.isNotEmpty,
      drawingsSettled: drawingsSettled,
    );

    if (choice == DeniedGpsCameraChoice.farm) {
      if (_fitFarmPoints(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
        points: farmPoints,
      )) {
        return;
      }
    }

    if (choice == DeniedGpsCameraChoice.drawings) {
      if (_fitFarmPoints(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
        points: drawingPoints,
      )) {
        return;
      }
    }

    if (choice == DeniedGpsCameraChoice.wait ||
        choice == DeniedGpsCameraChoice.farm ||
        choice == DeniedGpsCameraChoice.drawings) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForData;
      return;
    }

    ref.read(viewportStateProvider.notifier).state =
        InitialViewportState.aborted;
  }

  static bool _fitFarmPoints({
    required WidgetRef ref,
    required MapController mapController,
    required bool isMounted,
    required List<LatLng> points,
  }) {
    if (!isMounted || points.isEmpty) return false;
    if (_yieldIfUserMovedCamera(
      ref: ref,
      mapController: mapController,
      isMounted: isMounted,
    )) {
      return true;
    }
    try {
      mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(50),
        ),
      );
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.applied;
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _applyGpsViewport({
    required WidgetRef ref,
    required MapController mapController,
    required bool isMounted,
    required List<LatLng> farmPoints,
    required bool fieldsLoading,
  }) async {
    final locationState = ref.read(locationStateProvider);

    if (locationState == LocationState.checking) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForData;
      return;
    }

    if (locationBlocksGpsFix(locationState)) {
      await _applyDeniedGpsViewport(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
        farmPoints: farmPoints,
        fieldsLoading: fieldsLoading,
      );
      return;
    }

    if (locationState == LocationState.available) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForData;
      final locationService = LocationService();
      final position = await locationService.getCurrentPosition();

      if (!isMounted) return;

      final stillAllowed = shouldCommitGpsMove(
        viewport: ref.read(viewportStateProvider),
        explicitCameraIntent: ref.read(explicitMapCameraIntentProvider).armed,
      );
      if (!stillAllowed) return;
      if (_yieldIfUserMovedCamera(
        ref: ref,
        mapController: mapController,
        isMounted: isMounted,
      )) {
        return;
      }

      if (position != null) {
        mapController.move(position.position, 16.0);
        ref.read(viewportStateProvider.notifier).state =
            InitialViewportState.applied;
        return;
      }
      final fallback = resolveOfflineCamera(
        isProducer: false,
        hasStoredFarmPoints: farmPoints.isNotEmpty,
        fieldsLoading: fieldsLoading,
        gpsFixAvailable: false,
      );
      if (fallback == OfflineCameraChoice.storedFarm &&
          _fitFarmPoints(
            ref: ref,
            mapController: mapController,
            isMounted: isMounted,
            points: farmPoints,
          )) {
        return;
      }
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.waitingForData;
    }
  }

  static bool focusDrawingFeature({
    required MapController mapController,
    required DrawingFeature feature,
  }) {
    final points = <LatLng>[];
    final geometry = feature.geometry;

    if (geometry is DrawingPolygon) {
      for (final ring in geometry.coordinates) {
        points.addAll(ring.map((point) => LatLng(point[1], point[0])));
      }
    } else if (geometry is DrawingMultiPolygon) {
      for (final polygon in geometry.coordinates) {
        for (final ring in polygon) {
          points.addAll(ring.map((point) => LatLng(point[1], point[0])));
        }
      }
    }

    if (points.isEmpty) return false;

    mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(48),
      ),
    );
    return true;
  }
}
