// ADR-032 F3 — Orquestrador de build() extraído de private_map_screen.dart.
// Contém toda a lógica de composição do mapa: canvas, layers, overlays, controls, sheet.
// private_map_screen.dart delega 100% do build() para este widget.
//
// Callbacks são injetados pelo State para manter encapsulamento de lógica de negócio.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../../../core/state/map_ui_providers.dart';
import '../../../../core/state/map_state.dart';
import '../../../../core/state/story_chrome_state.dart';
import '../../../../core/config/map_config.dart';
import '../../../../core/constants/layout_constants.dart';
import '../../../../core/session/user_role.dart';
import '../../../../core/utils/map_logger.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../../../modules/drawing/presentation/coordinators/drawing_close_coordinator.dart';
import '../../../../modules/drawing/domain/drawing_state.dart';
import '../../../../modules/drawing/domain/drawing_feature_actions_mode.dart';
import '../../../../modules/drawing/domain/drawing_utils.dart';
import '../../../../modules/drawing/domain/models/drawing_models.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_delete_undo_snackbar.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_layers.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_map_gesture_overlay.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_state_indicator.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_edit_layer.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_vertex_handle_overlay.dart';
import '../../../../modules/consultoria/clients/presentation/providers/field_providers.dart';
import '../../../../modules/map/presentation/providers/map_location_mode_provider.dart';
import '../../../../core/geo/geo_json_polygon_geometry.dart';
import '../../../../modules/consultoria/occurrences/domain/occurrence.dart'
    as occ;
import '../../../../modules/settings/presentation/providers/user_profile_provider.dart';
import '../../../../modules/visitas/presentation/controllers/visit_controller.dart';
import '../../../../modules/dashboard/domain/location_settings.dart';
import '../../../../modules/dashboard/providers/location_providers.dart';
import '../handlers/map_location_handler.dart';
import '../handlers/visit_check_in_map_focus.dart';
import '../../../components/map/map_attribution_policy.dart';
import '../../../components/map/map_ndvi_load_progress_overlay.dart';
import '../../../components/map/widgets/map_canvas.dart';
import '../../../components/map/widgets/map_layers.dart';
import '../../../components/map/widgets/map_markers.dart';
import '../../../components/map/widgets/map_controls_overlay.dart';
import '../../../components/map/widgets/map_offline_widgets.dart';
import '../../../components/map/visit_route_stop_markers.dart';
import '../../../components/map/widgets/isolated_marker_layers.dart';
import '../../../components/map/widgets/draggable_pin_layer.dart';
import '../../../components/map/widgets/pin_position_correction_overlay.dart';
import '../../map/providers/pin_position_correction_provider.dart';
import '../../../components/map/widgets/map_long_press_hint.dart';
import '../../../components/map/campo_teste_sheet.dart';
import '../../../components/map/map_talhao_selection_toolbar.dart';
import '../../../components/map/widgets/map_state_boundaries_layer.dart';
import '../../../components/map/widgets/map_cardinal_flash_overlay.dart';
import '../../../components/map/widgets/map_locality_context_chip.dart';
import '../../../components/map/map_layers_sheet.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../components/map/widgets/producer_map_context_card.dart';
import '../../../components/map/map_sheet_state.dart';
import '../../../../core/design/sf_icons.dart';
import '../providers/map_armed_mode_provider.dart';
import '../providers/map_ready_state_provider.dart';
import '../providers/map_session_camera_provider.dart';
import '../providers/field_hit_index_provider.dart';
import '../utils/map_camera_snapshot_throttle.dart';
import 'armed_mode_banner.dart';
import '../layers/field_ndvi_overlay_layer.dart';
import '../layers/linked_consultant_field_layer.dart';
import '../layers/talhao_polygon_layer.dart';
import 'drawing_map_behavior_listener.dart';
import 'map_session_data_reload.dart';
import 'map_performance_hosts.dart';

/// Orquestrador do build() de PrivateMapScreen.
///
/// ADR-032 F3: Extrai composição de layers/overlays/controls do build() principal.
/// Reduz private_map_screen.dart de ~708 linhas para <400 linhas.
///
/// Responsabilidades:
/// - Composição do FlutterMap canvas (tiles, layers, markers)
/// - Empilhamento de overlays (GPS, drawing state, armed banner)
/// - Posicionamento de controles (zoom, location, layer switcher)
/// - Gerenciamento do MapBottomSheet no Stack
///
/// Callbacks injetados pelo State para manter lógica de negócio encapsulada.
class MapBuildOrchestrator extends ConsumerWidget {
  final MapController mapController;
  final void Function(MapSheetState? state, String reason) setSheetState;
  final void Function(double lat, double lng) openOccurrenceSheet;
  final void Function(double lat, double lng) dropAreaVisitadaPin;
  final VoidCallback onAreaVisitada;
  final void Function(TapPosition tapPos, LatLng latLng) handleMapLongPress;
  final Future<void> Function() finishDrawing;
  final void Function() toggleDrawMode;
  final void Function() centerOnUser;
  final ValueChanged<MapLocationMode> onLocationModeChanged;
  final VoidCallback stopFollowing;
  final void Function(occ.Occurrence occurrence) handleOccurrencePinTap;
  final void Function() applyInitialViewport;
  final Future<void> Function() downloadOfflineArea;
  final bool absorbMapPointers;
  final bool showLongPressHint;
  final VoidCallback? onMapUserInteraction;

  const MapBuildOrchestrator({
    super.key,
    required this.mapController,
    required this.setSheetState,
    required this.openOccurrenceSheet,
    required this.dropAreaVisitadaPin,
    required this.onAreaVisitada,
    required this.handleMapLongPress,
    required this.finishDrawing,
    required this.toggleDrawMode,
    required this.centerOnUser,
    required this.onLocationModeChanged,
    required this.stopFollowing,
    required this.handleOccurrencePinTap,
    required this.applyInitialViewport,
    required this.downloadOfflineArea,
    this.absorbMapPointers = false,
    this.showLongPressHint = false,
    this.onMapUserInteraction,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stopwatch = Stopwatch()..start();

    final drawingMetrics = ref.watch(drawingMapMetricsProvider);
    final activeLayer = ref.watch(activeLayerProvider);
    final isMapReady = ref.watch(mapReadyStateProvider);
    final tileConfig = MapConfig.tileConfigForLayer(
      activeLayer,
      mapTilerApiKey: MapConfig.kMapTilerApiKey,
    );

    // Seleciona só campos que afetam drag — evita rebuild do canvas no GPS/métricas.
    final freehandInteraction = ref.watch(
      drawingControllerProvider.select(
        (c) => (c.currentTool, c.currentState, c.isFreehandStrokeActive),
      ),
    );
    final pivotLocksDrag = ref.watch(
      drawingControllerProvider.select((c) => c.locksMapDragForPivot),
    );
    final pinCorrectionActive = ref.watch(
      pinPositionCorrectionProvider.select((s) => s != null),
    );
    final disableMapDrag =
        pinCorrectionActive ||
        pivotLocksDrag ||
        (freehandInteraction.$1 == DrawingTool.freehand &&
            (freehandInteraction.$2 == DrawingState.armed ||
                freehandInteraction.$2 == DrawingState.drawing ||
                freehandInteraction.$3));
    final sessionCamera = resolveMapCanvasSessionCamera(
      saved: ref.read(mapSessionCameraProvider),
      explicitCameraIntent: mapEntryHasExplicitCameraDestination(
        uri: GoRouterState.of(context).uri,
        hasStoryReturn: ref.read(storyReturnPointProvider) != null,
      ),
    );
    final suppressMapMarkerTaps =
        ref.watch(
          drawingControllerProvider.select((c) => c.suppressesMapContextTaps),
        ) ||
        ref.watch(pinPositionCorrectionProvider.select((s) => s != null));
    final excludedOccurrenceMarkerId = ref.watch(
      pinPositionCorrectionProvider.select(
        (s) => s?.kind == PinCorrectionKind.occurrence ? s?.entityId : null,
      ),
    );
    final excludedMarketingMarkerId = ref.watch(
      pinPositionCorrectionProvider.select(
        (s) => s?.kind == PinCorrectionKind.marketing ? s?.entityId : null,
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      stopwatch.stop();
      MapLogger.logRenderTime(stopwatch.elapsedMilliseconds);
    });

    final holeCutBanner =
        drawingMetrics.holeCutActive &&
            drawingMetrics.state == DrawingState.armed
        ? 'Desenhe o recorte dentro do talhão'
        : null;

    // Com o sheet "Salvar talhão" aberto, a faixa "Revisar e confirmar"
    // cobria o título: o próprio sheet já diz o que fazer.
    final reviewSheetOpen =
        drawingMetrics.state == DrawingState.reviewing &&
        ref.watch(
          mapSheetStateProvider.select((s) => s?.type == MapSheetType.draw),
        );

    return DrawingStateOverlay(
      state: reviewSheetOpen ? DrawingState.idle : drawingMetrics.state,
      tool: drawingMetrics.tool,
      message: holeCutBanner,
      child: Stack(
        children: [
          const MapGeofenceLifecycleHost(),
          MapInitialViewportListener(
            applyInitialViewport: applyInitialViewport,
          ),
          AbsorbPointer(
            absorbing: absorbMapPointers,
            child: MapCanvas(
              mapController: mapController,
              initialCenter: sessionCamera?.center,
              initialZoom: sessionCamera?.zoom,
              interactionOptions: disableMapDrag
                  ? const InteractionOptions(
                      flags: kPrivateMapDrawingLockedInteractionFlags,
                    )
                  : null,
              onMapReady: () {
                // Norte para cima no boot — evita câmera residual / IPA antigo
                // com course-up GNSS deixando norte nas laterais.
                mapController.rotate(0);
                ref.read(mapCameraRotationProvider.notifier).state = 0;
                // ADR-032 F1: _isMapReady → mapReadyStateProvider
                ref.read(mapReadyStateProvider.notifier).state = true;
                ref
                    .read(mapCameraSnapshotProvider.notifier)
                    .state = MapCameraSnapshot(
                  center: mapController.camera.center,
                  zoom: mapController.camera.zoom,
                  visibleBounds: mapController.camera.visibleBounds,
                );
                rememberMapSessionCamera(
                  container: ProviderScope.containerOf(context, listen: false),
                  center: mapController.camera.center,
                  zoom: mapController.camera.zoom,
                  viewportApplied:
                      ref.read(viewportStateProvider) ==
                      InitialViewportState.applied,
                  userMovedMap: false,
                );
                applyInitialViewport();
              },
              onTap: (tapPos, point) {
                onMapUserInteraction?.call();
                final drawCtrl = ref.read(drawingControllerProvider);

                // 🎯 Prioridade 1: modos armados do mapa (antes de desenho/talhão)
                final armedMode = ref.read(armedModeProvider);
                if (armedMode == ArmedMode.occurrences) {
                  ref.read(armedModeProvider.notifier).state = ArmedMode.none;
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  openOccurrenceSheet(point.latitude, point.longitude);
                  return;
                }
                if (armedMode == ArmedMode.areaVisitada) {
                  ref.read(armedModeProvider.notifier).state = ArmedMode.none;
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  dropAreaVisitadaPin(point.latitude, point.longitude);
                  return;
                }

                // 🎯 Prioridade 2: vértices de desenho (armed/drawing) — antes do
                // guard contextual que bloqueia talhão/pins em reviewing/editing.
                if (drawCtrl.currentState == DrawingState.drawing ||
                    drawCtrl.currentState == DrawingState.armed) {
                  if (drawCtrl.currentTool != DrawingTool.freehand) {
                    final tol = DrawingUtils.vertexHitToleranceMeters(
                      mapController.camera,
                      hitPx: DrawingUtils.editVertexHitPx,
                    );
                    if (drawCtrl.currentPoints.length >= 2 &&
                        drawCtrl.applySketchMapTap(
                          point,
                          mapController.camera,
                        )) {
                      return;
                    }
                    final hit = drawCtrl.findSketchVertexIndexNear(point, tol);
                    if (hit != null) {
                      if (hit == 0 &&
                          drawCtrl.selectedSketchVertexIndex == 0 &&
                          drawCtrl.canFinishDrawing) {
                        finishDrawing();
                      } else {
                        drawCtrl.selectSketchVertex(hit);
                      }
                      return;
                    }
                    if (drawCtrl.selectedSketchVertexIndex != null ||
                        drawCtrl.isDraggingSketchVertex) {
                      drawCtrl.clearSketchVertexSelection();
                      return;
                    }
                    drawCtrl.appendDrawingPoint(point);
                  }
                  return;
                }

                // 🎯 Prioridade 3: seleção de vértice em edição — antes do guard
                // contextual (marker pode falhar; map onTap é fallback).
                if (drawCtrl.currentState == DrawingState.editing &&
                    drawCtrl.liveGeometry is DrawingPolygon) {
                  drawCtrl.applyEditMapTap(
                    point,
                    vertexToleranceMeters:
                        DrawingUtils.vertexHitToleranceMeters(
                          mapController.camera,
                          hitPx: DrawingUtils.editVertexHitPx,
                        ),
                    edgeToleranceMeters: DrawingUtils.vertexHitToleranceMeters(
                      mapController.camera,
                      hitPx: DrawingUtils.editEdgeHitPx,
                    ),
                    camera: mapController.camera,
                  );
                  return;
                }

                if (drawCtrl.suppressesMapContextTaps) {
                  return;
                }

                if (drawCtrl.isMultiSelectEnabled ||
                    drawCtrl.currentState == DrawingState.idle ||
                    drawCtrl.currentState == DrawingState.selected) {
                  // Teste fica por cima do talhão: o toque abre os dados dele
                  // e as avaliações ligadas, em vez de cair no talhão de baixo.
                  final teste = drawCtrl.isMultiSelectEnabled
                      ? null
                      : drawCtrl.findTesteAt(point);
                  if (teste != null) {
                    HapticFeedback.selectionClick();
                    showCampoTesteSheet(
                      context: context,
                      feature: teste,
                      onEditContour: () => drawCtrl.selectFeature(
                        teste,
                        actionsMode: DrawingFeatureActionsMode.compact,
                      ),
                    );
                    return;
                  }
                  final drawingFeature = drawCtrl.findFeatureAt(point);
                  if (drawingFeature != null) {
                    if (drawCtrl.isMultiSelectEnabled) {
                      drawCtrl.toggleFeatureSelection(drawingFeature);
                    } else {
                      drawCtrl.selectFeature(
                        drawingFeature,
                        actionsMode: DrawingFeatureActionsMode.compact,
                      );
                    }
                    HapticFeedback.selectionClick();
                    return;
                  }
                  if (drawCtrl.selectedFeature != null &&
                      drawCtrl.featureActionsMode ==
                          DrawingFeatureActionsMode.compact &&
                      !drawCtrl.isMultiSelectEnabled) {
                    drawCtrl.selectFeature(null);
                    HapticFeedback.lightImpact();
                  }
                }

                // 🎯 Comportamento normal: Seleção de talhão
                final selectedTalhaoId = ref.read(selectedTalhaoIdProvider);
                final hitIndex = ref.read(fieldHitIndexProvider);
                String? hitId;
                if (hitIndex != null) {
                  hitId = hitIndex.hitTest(
                    point,
                    (p, geometry) => geoJsonContainsLatLngMap(geometry, p),
                  );
                }

                if (hitId != null) {
                  ref.read(selectedTalhaoIdProvider.notifier).state = hitId;
                  HapticFeedback.selectionClick();
                } else if (selectedTalhaoId != null) {
                  // Deselect if tapping empty space
                  ref.read(selectedTalhaoIdProvider.notifier).state = null;
                  HapticFeedback.lightImpact();
                }
              },
              onLongPress: (tapPos, point) {
                if (ref
                    .read(drawingControllerProvider)
                    .suppressesMapContextTaps) {
                  return;
                }

                final armedMode = ref.read(armedModeProvider);
                if (armedMode == ArmedMode.occurrences) {
                  ref.read(armedModeProvider.notifier).state = ArmedMode.none;
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  openOccurrenceSheet(point.latitude, point.longitude);
                  return;
                }
                if (armedMode == ArmedMode.areaVisitada) {
                  ref.read(armedModeProvider.notifier).state = ArmedMode.none;
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  dropAreaVisitadaPin(point.latitude, point.longitude);
                  return;
                }

                handleMapLongPress(tapPos, point);
              },
              onPositionChanged: (pos, hasGesture) {
                if (hasGesture) {
                  onMapUserInteraction?.call();
                }
                ref.read(mapCameraRotationProvider.notifier).state =
                    pos.rotation;
                MapCameraSnapshotThrottle.publish(
                  ProviderScope.containerOf(context, listen: false),
                  MapCameraSnapshot(
                    center: pos.center,
                    zoom: pos.zoom,
                    visibleBounds: pos.visibleBounds,
                  ),
                );
                rememberMapSessionCamera(
                  container: ProviderScope.containerOf(context, listen: false),
                  center: pos.center,
                  zoom: pos.zoom,
                  viewportApplied:
                      ref.read(viewportStateProvider) ==
                      InitialViewportState.applied,
                  userMovedMap: hasGesture,
                );
                if (hasGesture) {
                  final locationMode = ref.read(mapLocationModeProvider);
                  if (locationMode == MapLocationMode.following ||
                      locationMode == MapLocationMode.northLocked) {
                    final userRotation = pos.rotation;
                    ref.read(mapLocationModeProvider.notifier).state =
                        MapLocationMode.idle;
                    stopFollowing();
                    // Preserva rotação do gesto — stopFollowing zera para
                    // north-up residual; em idle o usuário pode ter rotacionado.
                    if (userRotation.abs() >
                        kMapNorthCompassVisibleRotationDeg) {
                      mapController.rotate(userRotation);
                      ref.read(mapCameraRotationProvider.notifier).state =
                          userRotation;
                    }
                  }

                  MapLogger.logEvent(
                    'Pan/Zoom/Rotate: Center='
                    '${pos.center.latitude.toStringAsFixed(4)},'
                    '${pos.center.longitude.toStringAsFixed(4)} '
                    'Zoom=${pos.zoom.toStringAsFixed(1)} '
                    'Rot=${pos.rotation.toStringAsFixed(1)}',
                  );
                }
              },
              maxZoom: tileConfig.maxZoom,
              children: [
                // Layer base de tiles
                const MapLayersWidget(),

                const MapStateBoundariesLayer(),

                // Cobertura offline baixada para a camada ativa
                const MapOfflineCoverageLayer(),

                // Polígonos de talhões
                // ADR-030 F3: extraído para TalhaoPolygonLayer
                const TalhaoPolygonLayer(),
                const LinkedConsultantFieldLayer(),

                const FieldNdviOverlayLayer(),

                // Camada de Desenho
                // 🔧 FIX-DRAW-RACE: Usar ref.read() para evitar referência stale
                DrawingLayerWidget(
                  controller: ref.read(drawingControllerProvider),
                  onFeatureTap: (feature) {
                    final drawCtrl = ref.read(drawingControllerProvider);
                    if (drawCtrl.suppressesMapContextTaps) return;
                    ref
                        .read(drawingControllerProvider)
                        .selectFeature(
                          feature,
                          actionsMode: DrawingFeatureActionsMode.compact,
                        );
                    HapticFeedback.selectionClick();
                  },
                  onDrawingComplete: finishDrawing,
                ),

                // 🔧 Camada de Edição (Vertex Handles)
                DrawingEditLayer(
                  controller: ref.read(drawingControllerProvider),
                  mapController: mapController,
                ),

                const FieldNdviColorLegendLayer(),

                // 🔒 MARKERS ISOLADOS: Não rebuildam por GPS/zoom/pan
                AbsorbPointer(
                  absorbing: suppressMapMarkerTaps,
                  child: const MapMarkersWidget(),
                ),

                // Markers de Marketing (embaixo; a foto não cobre o pino)
                AbsorbPointer(
                  absorbing: suppressMapMarkerTaps,
                  child: IsolatedMarketingMarkersLayer(
                    excludedMarkerId: excludedMarketingMarkerId,
                  ),
                ),

                // Markers de ocorrências (por cima; pin continua tocável)
                AbsorbPointer(
                  absorbing: suppressMapMarkerTaps,
                  child: IsolatedOccurrenceMarkersLayer(
                    onOccurrenceTap: handleOccurrencePinTap,
                    excludedMarkerId: excludedOccurrenceMarkerId,
                  ),
                ),

                Consumer(
                  builder: (context, ref, _) {
                    final destination = ref.watch(
                      destinationCoordinateMarkerProvider,
                    );
                    if (destination == null) return const SizedBox.shrink();
                    return MarkerLayer(
                      markers: [
                        Marker(
                          point: destination,
                          width: 40,
                          height: 40,
                          alignment: Alignment.topCenter,
                          child: const Icon(
                            SFIcons.pinFill,
                            size: 36,
                            color: PremiumTokens.brandGreen,
                            shadows: [
                              Shadow(
                                color: Color(0x66000000),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),

                const VisitRouteStopMarkers(),

                // 🎯 ÚNICA LAYER QUE REBUILDA: Localização GPS
                const IsolatedUserLocationLayer(),

                RichAttributionWidget(
                  attributions: [TextSourceAttribution(tileConfig.attribution)],
                  showFlutterMapAttribution: false,
                  alignment: AttributionAlignment.bottomLeft,
                  // Sem auto-expand: o popup preto parecia "sombra" no mapa.
                  // Atribuição continua acessível pelo botão info.
                  popupInitialDisplayDuration:
                      kMapAttributionPopupInitialDuration,
                  popupBorderRadius: BorderRadius.circular(8),
                  popupBackgroundColor: Colors.black.withValues(alpha: 0.72),
                ),
              ],
            ),
          ),

          DrawingMapGestureOverlay(
            mapController: mapController,
            isMapReady: isMapReady,
          ),

          RepaintBoundary(
            child: _MapControlsHost(
              mapController: mapController,
              drawingMetrics: drawingMetrics,
              setSheetState: setSheetState,
              centerOnUser: centerOnUser,
              onLocationModeChanged: onLocationModeChanged,
              toggleDrawMode: toggleDrawMode,
              downloadOfflineArea: downloadOfflineArea,
              finishDrawing: finishDrawing,
              onMapUserInteraction: onMapUserInteraction,
            ),
          ),
          const MapSessionDataReload(),
          DrawingMapBehaviorListener(
            mapController: mapController,
            isMapReady: isMapReady,
            onCenterOnUser: centerOnUser,
          ),
          const MapGpsOverlaysHost(),
          const MapLocalityContextChip(),
          const MapCardinalFlashOverlay(),
          const MapNdviLoadProgressOverlay(),
          MapBottomSheetOverlayHost(
            setSheetState: setSheetState,
            onLocationRequested: centerOnUser,
            onFocusDrawingFeature: (feature) =>
                focusDrawingFeatureOnMap(mapController, feature),
            onAreaVisitada: onAreaVisitada,
          ),
          const ArmedModeBanner(),
          DrawingVertexHandleOverlay(
            controller: ref.read(drawingControllerProvider),
            mapController: mapController,
            onPolygonClose: finishDrawing,
          ),
          DraggablePinLayer(mapController: mapController),
          const PinPositionCorrectionOverlay(),
          MapLongPressHint(visible: showLongPressHint),
          MapTalhaoSelectionToolbar(
            mapController: mapController,
            setSheetState: setSheetState,
            onCollapseDrawSheet: () {
              final sheet = ref.read(mapSheetStateProvider);
              if (sheet?.type == MapSheetType.draw) {
                setSheetState(null, 'compact toolbar: collapse draw sheet');
              }
            },
          ),
        ],
      ),
    );
  }
}

class _MapControlsHost extends ConsumerWidget {
  const _MapControlsHost({
    required this.mapController,
    required this.drawingMetrics,
    required this.setSheetState,
    required this.centerOnUser,
    required this.onLocationModeChanged,
    required this.toggleDrawMode,
    required this.downloadOfflineArea,
    required this.finishDrawing,
    this.onMapUserInteraction,
  });

  final MapController mapController;
  final DrawingMapMetrics drawingMetrics;
  final void Function(MapSheetState? state, String reason) setSheetState;
  final VoidCallback centerOnUser;
  final ValueChanged<MapLocationMode> onLocationModeChanged;
  final VoidCallback toggleDrawMode;
  final Future<void> Function() downloadOfflineArea;
  final Future<void> Function() finishDrawing;
  final VoidCallback? onMapUserInteraction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sheetIsDraw = ref.watch(
      mapSheetStateProvider.select((s) => s?.type == MapSheetType.draw),
    );
    // Fatia A fecha o sheet em editing; Check-in/coluna continuam em modo desenho.
    final drawingActive =
        drawingMetrics.state == DrawingState.drawing ||
        drawingMetrics.state == DrawingState.editing;
    final isDrawMode = sheetIsDraw || drawingActive;
    final isCampoTestArmed = ref.watch(
      drawingControllerProvider.select(
        (c) => c.isSketchingTest && c.currentState == DrawingState.armed,
      ),
    );
    final isMapReady = ref.watch(mapReadyStateProvider);
    final isProdutor = ref.watch(
      currentUserRoleProvider.select((r) => r.isProdutor),
    );

    return MapControlsOverlay(
      onCenterUser: centerOnUser,
      onLocationModeChanged: onLocationModeChanged,
      onOpenMapTools: () {
        if (drawingMetrics.state == DrawingState.editing) {
          return;
        }
        onMapUserInteraction?.call();
        toggleDrawMode();
      },
      isCampoTestArmed: isCampoTestArmed,
      onLongPressMapTools: () {
        if (drawingMetrics.state == DrawingState.editing) {
          return;
        }
        onMapUserInteraction?.call();
        showSoloForteSheet<void>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          maxHeightFraction: 0.52,
          builder: (sheetContext) => LayersSheet(
            onClose: () =>
                Navigator.of(sheetContext, rootNavigator: false).pop(),
            onDownloadOfflineArea: downloadOfflineArea,
          ),
        );
      },
      isDrawMode: isDrawMode,
      isCheckInActive: ref.watch(
        visitControllerProvider.select(
          (v) => v.valueOrNull?.status == 'active',
        ),
      ),
      showCheckInAction: !isProdutor,
      topLeftCard: isProdutor
          ? ProducerMapContextCard(
              onFocusPoints: (points) =>
                  fitVisitFocusPointsOnMap(mapController, points),
            )
          : null,
      drawingState: drawingMetrics.state,
      holeCutActive: drawingMetrics.holeCutActive,
      onFinishDrawing: finishDrawing,
      onCancelDrawing: () {
        final wasHoleCut = ref.read(drawingControllerProvider).isCuttingHole;
        ref.read(drawingControllerProvider).cancelOperation();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              wasHoleCut ? 'Recorte cancelado' : 'Desenho cancelado',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      onSaveEdit: () {
        ref.read(drawingControllerProvider).saveEdit();
      },
      onCancelEdit: () => ref.read(drawingControllerProvider).cancelEdit(),
      onUndoEdit: () => ref.read(drawingControllerProvider).undoEdit(),
      onStartHoleCutFromEdit: () {
        ref.read(drawingControllerProvider).startHoleCutFromEdit();
      },
      onStartHoleCutFromDrawing: () =>
          ref.read(drawingControllerProvider).startHoleCutFromDrawing(),
      drawingTool: drawingMetrics.tool,
      canStartHoleCutFromSketch: ref.watch(
        drawingControllerProvider.select((c) => c.canStartHoleCutFromSketch),
      ),
      onRemoveHoleRing: () =>
          ref.read(drawingControllerProvider).removeSelectedHoleRing(),
      editHasHoleRings: ref.watch(
        drawingControllerProvider.select((c) => c.editHoleRingCount > 0),
      ),
      canRemoveHoleRing: ref.watch(
        drawingControllerProvider.select((c) => c.canRemoveHoleRing),
      ),
      onRemoveVertex: () =>
          ref.read(drawingControllerProvider).removeSelectedVertex(),
      canRemoveVertex: ref.watch(
        drawingControllerProvider.select((c) => c.canRemoveSelectedVertex),
      ),
      onDeleteEditingFeature: () async {
        final controller = ref.read(drawingControllerProvider);
        final feature = controller.selectedFeature;
        if (feature == null) return;
        final nome = feature.properties.nome;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Excluir talhão?'),
            content: Text('O talhão "$nome" será removido do mapa.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Excluir'),
              ),
            ],
          ),
        );
        if (ok != true || !context.mounted) return;
        controller.cancelEdit();
        controller.deleteFeature(feature.id);
        showDrawingDeleteUndoSnackBar(
          context: context,
          deletedFeature: feature,
          controller: controller,
        );
      },
      onUndoDrawing: () =>
          ref.read(drawingControllerProvider).undoDrawingPoint(),
      canUndo: drawingMetrics.canUndo,
      measurementAreaHa: drawingMetrics.measureAreaHa,
      measurementPerimeterKm: drawingMetrics.measurePerimeterKm,
      vertexDragPreview: ref.read(drawingControllerProvider).vertexDragPreview,
      measurementAzimuthDeg: drawingMetrics.measureAzimuthDeg,
      gpsAccuracyM: drawingMetrics.gpsAccuracyM ?? 0,
      editingFieldName: drawingMetrics.state == DrawingState.editing
          ? ref.watch(
              drawingControllerProvider.select(
                (c) => c.selectedFeature?.properties.nome,
              ),
            )
          : null,
      currentCenter: isMapReady
          ? mapController.camera.center
          : const LatLng(0, 0),
      currentZoom: isMapReady ? mapController.camera.zoom : 13.0,
      onTabSelected: (index, source) async {
        final sheetTypeMap = {
          2: MapSheetType.occurrences,
          3: MapSheetType.checkIn,
          4: MapSheetType.layers,
        };

        final currentType = ref.read(mapSheetStateProvider)?.type;
        final newType = sheetTypeMap[index];

        if (currentType == MapSheetType.draw && currentType != newType) {
          final decision = await DrawingCloseCoordinator.handle(
            context,
            controller: ref.read(drawingControllerProvider),
            intent: DrawingCloseIntent.switchPanel,
          );
          if (!decision.shouldCloseSheet) {
            return;
          }
          if (!context.mounted) {
            return;
          }
        }

        if (currentType == newType) {
          if (ref.read(isModalOpenProvider)) {
            Navigator.of(context).pop();
          }
          setSheetState(
            null,
            'MapControlsOverlay: Toggle Close (Source: $source)',
          );
        } else {
          if (newType == MapSheetType.checkIn) {
            final isActive =
                ref.read(visitControllerProvider).valueOrNull?.status ==
                'active';
            if (!isActive) {
              final locationFix = ref.read(locationStreamProvider).valueOrNull;
              if (!isStreamFixAcceptableForCheckInPreview(locationFix)) {
                if (locationFix != null) {
                  MapLocationHandler.showGpsLowAccuracyMessage(
                    context: context,
                    accuracyMeters: locationFix.effectiveAccuracyM,
                  );
                } else {
                  MapLocationHandler.showGPSRequiredMessage(
                    ref: ref,
                    context: context,
                  );
                }
                return;
              }
            }
          }

          if (ref.read(isModalOpenProvider)) {
            Navigator.of(context).pop();
            ref.read(modalGenerationProvider.notifier).state++;
            ref.read(isModalOpenProvider.notifier).state = false;
          }
          setSheetState(
            MapSheetState(type: newType!),
            'MapControlsOverlay: Select Tab $newType (Source: $source)',
          );
        }
        ref.read(pendingOccurrenceLocationProvider.notifier).state = null;
      },
    );
  }
}
