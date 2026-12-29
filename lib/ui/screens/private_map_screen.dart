import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/router/app_routes.dart';
import '../../core/state/map_ui_providers.dart';
import '../../core/state/story_chrome_state.dart';
import '../../core/state/map_long_press_hand_enabled.dart';
import '../../core/state/map_state.dart';
import '../../core/config/map_config.dart';
import '../../core/providers/connectivity_provider.dart';
import '../../core/services/offline_tile_cache_service.dart';
import '../../modules/consultoria/clients/presentation/providers/field_providers.dart'
    show selectedTalhaoIdProvider;
import '../../modules/auth/services/auth_service.dart';
import '../../core/utils/app_logger.dart';
import '../../core/contracts/i_drawing_visible_field_resolver_provider.dart';
import '../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../modules/drawing/presentation/providers/drawing_sync_quota_feedback_provider.dart';
import '../../modules/drawing/presentation/widgets/drawing_sync_quota_snackbar.dart';
import '../../modules/planos/infra/drawing_sync_quota_adapter.dart';
import '../../modules/planos/presentation/providers/plano_providers.dart';
import '../../modules/drawing/domain/drawing_state.dart';
import '../../modules/drawing/domain/drawing_feature_actions_mode.dart';
import '../../modules/drawing/domain/models/drawing_models.dart';
import '../../modules/dashboard/providers/location_providers.dart';
import '../../modules/dashboard/services/location_service.dart';
import '../../modules/consultoria/occurrences/domain/occurrence.dart' as occ;
import '../../modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import '../../core/contracts/i_marketing_case_reports_lookup_provider.dart';
import '../../modules/marketing/domain/entities/campo_teste_case_seed.dart';
import '../../modules/marketing/domain/enums/case_tipo.dart';
import '../../modules/marketing/presentation/providers/campo_teste_edicao_pedido.dart';
import '../../modules/marketing/presentation/providers/marketing_providers.dart';
import '../components/map/map_camera_ease.dart';
import '../components/map/map_offline_download_sheet.dart';
import '../components/map/map_sheet_state.dart';
import '../components/map/widgets/location_export_bottom_sheet.dart';
import '../components/map/widgets/map_mark_sheet.dart';
import 'map/campo_teste_case_handoff.dart';
import '../theme/premium/design_tokens.dart';
import 'map/utils/map_camera_snapshot_throttle.dart';
import 'map/utils/map_empty_area_hit_test.dart';
import '../../core/infra/preferences_service.dart';
import 'map/utils/map_long_press_hint_policy.dart';
import 'map/utils/map_long_press_hint_scheduler.dart';
import 'map/utils/map_long_press_prefs.dart';
// 🔧 MODAL: imports para sheets dos tipos não-draw
// (conteúdo migrado para map_sheet_content_builder.dart — ADR-031 F3)
import '../../core/state/hidden_occurrences_state.dart';
import '../../modules/consultoria/occurrences/domain/occurrence_same_point.dart';
import '../../modules/consultoria/occurrences/presentation/widgets/occurrence_detail_sheet.dart';
import '../../modules/consultoria/occurrences/presentation/widgets/occurrence_same_point_sheet.dart';
import 'map/providers/map_armed_mode_provider.dart';
import 'map/providers/map_ready_state_provider.dart';
import 'map/providers/map_session_camera_provider.dart';
import '../../modules/map/presentation/providers/map_location_mode_provider.dart';
import 'map/providers/pin_position_correction_provider.dart';
import 'map/widgets/map_build_orchestrator.dart';
import 'map/handlers/map_location_handler.dart';
import 'map/controllers/map_viewport_controller.dart';
import 'map/controllers/map_sheet_controller.dart';
import 'map/handlers/drawing_focus_sheet_policy.dart';
import 'map/handlers/linked_field_map_focus.dart';
import 'map/handlers/map_first_query_handler.dart';
import 'map/handlers/visit_check_in_map_focus.dart';

// ADR-032 F1: _isMapReady migrado → mapReadyStateProvider (autoDispose).
// Bloqueador restante: _setSheetState (modal state).

// ════════════════════════════════════════════════════════════════
// GOVERNANCE ADR-025 — DT-025-5
// Este arquivo está em ~900 linhas. PROIBIDO adicionar código inline.
// Toda nova funcionalidade DEVE ser extraída para widget separado em
// lib/ui/components/map/ e apenas referenciada aqui. Ver ADR-025 §6.
// ════════════════════════════════════════════════════════════════
class PrivateMapScreen extends ConsumerStatefulWidget {
  const PrivateMapScreen({super.key});

  @override
  ConsumerState<PrivateMapScreen> createState() => _PrivateMapScreenState();
}

class _PrivateMapScreenState extends ConsumerState<PrivateMapScreen> {
  final MapController _mapController = MapController();
  // 🔧 LIFECYCLE: Referência cacheada do DrawingController.
  // Capturada no build() para uso seguro no dispose() SEM ref.read().
  // ref é invalidado em deactivate() (antes de dispose()) — ADR-008.
  dynamic _drawingController;
  ProviderContainer? _sessionCameraContainer;
  bool _restoreSessionCameraOnBoot = false;
  String? _handledMapFirstUri;
  bool _actionsSheetOpen = false;
  bool _showLongPressHint = false;
  // A mão aparece no máximo uma vez por abertura do mapa e some sozinha.
  bool _longPressHintConsumed = false;
  Timer? _longPressHintTimer;

  @override
  void initState() {
    super.initState();
    // Inicializar GPS ao carregar a tela
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 🛡 LIFECYCLE GUARD: Se o widget foi disposed durante a transição
      // de rota (duplo evento onAuthStateChange do Supabase), o ref já
      // está invalidado. Sem este guard → BadState crash na inicialização.
      if (!mounted) return;

      ref.read(marketingCasesProvider.notifier).load();
      ref.read(locationStateProvider.notifier).init();
      _consumeCampoTesteEdicaoPedido();
      // Volta da story: a câmera é do case, o GPS não pode passar por cima.
      if (ref.read(storyReturnPointProvider) == null) {
        _requestLocationPermission(centerOnUser: !_restoreSessionCameraOnBoot);
      }
      _syncLongPressHint();

      // Bootstrap silencioso: garantir perfil completo.
      // Fire-and-forget — sem await, sem loading, sem rebuild.
      // Cobre edge case de perfil eternamente vazio após email confirmation.
      ref.read(authServiceProvider.notifier).ensureProfileComplete().catchError(
        (e) {
          // 🛡 LIFECYCLE GUARD: callback async pode executar após dispose
          if (!mounted) return;
          AppLogger.debug(
            'Profile bootstrap silencioso falhou (não-crítico): $e',
            tag: 'MapBootstrap',
          );
        },
      );
    });
  }

  bool _canShowLongPressHint() {
    if (!ref.read(mapLongPressHandEnabledProvider)) return false;
    if (_actionsSheetOpen) return false;
    if (ref.read(selectedTalhaoIdProvider) != null) return false;
    if (!_longPressHintAreaIsFree()) return false;
    return mapLongPressHintEnvironmentReady(
      mapReady: ref.read(mapReadyStateProvider),
      armedMode: ref.read(armedModeProvider),
      sheetState: ref.read(mapSheetStateProvider),
      isModalOpen: ref.read(isModalOpenProvider),
      drawingSuppressesTaps: ref
          .read(drawingControllerProvider)
          .suppressesMapContextTaps,
    );
  }

  /// A mão (e a legenda) ficam no centro do mapa: só aparece se não houver
  /// ocorrência, case ou publicação embaixo dela.
  bool _longPressHintAreaIsFree() {
    if (!ref.read(mapReadyStateProvider)) return true;
    final camera = _mapController.camera;
    final size = camera.size;
    final center = Offset(size.x / 2, size.y * 0.44);
    // Mão + legenda + margem do raio do pin.
    final area = Rect.fromCenter(
      center: center.translate(0, 10),
      width: 260,
      height: 140,
    ).inflate(28);

    final points = <LatLng>[
      for (final o in ref.read(occurrencesListProvider).valueOrNull ?? const [])
        if (o.lat != null && o.long != null) LatLng(o.lat!, o.long!),
      for (final c in ref.read(publishedCasesProvider)) LatLng(c.lat, c.lng),
      for (final p in ref.read(publicacoesDataProvider).valueOrNull ?? const [])
        LatLng(p.latitude, p.longitude),
    ];
    for (final pt in points) {
      final sp = camera.latLngToScreenPoint(pt);
      if (area.contains(Offset(sp.x, sp.y))) return false;
    }
    return true;
  }

  void _syncLongPressHint() {
    if (!mounted) return;
    final envOk = _canShowLongPressHint();
    if (_showLongPressHint) {
      if (!envOk) _hideLongPressHint();
      return;
    }
    if (!envOk || _longPressHintConsumed) return;
    final history = MapLongPressHintHistory(
      ref.read(preferencesServiceProvider),
    );
    final now = DateTime.now();
    if (!history.shouldShow(now)) {
      _longPressHintConsumed = true;
      return;
    }
    _longPressHintConsumed = true;
    history.recordShown(now);
    setState(() => _showLongPressHint = true);
    _longPressHintTimer = Timer(kMapLongPressHintDuration, _hideLongPressHint);
  }

  void _hideLongPressHint() {
    _longPressHintTimer?.cancel();
    _longPressHintTimer = null;
    if (!mounted || !_showLongPressHint) return;
    setState(() => _showLongPressHint = false);
  }

  void _listenLongPressHintLifecycle() {
    ref.listen<bool>(mapReadyStateProvider, (prev, next) {
      _syncLongPressHint();
    });
    ref.listen<MapSheetState?>(mapSheetStateProvider, (prev, next) {
      _syncLongPressHint();
    });
    ref.listen<bool>(isModalOpenProvider, (prev, next) {
      _syncLongPressHint();
    });
    ref.listen<ArmedMode>(armedModeProvider, (prev, next) {
      _syncLongPressHint();
    });
    ref.listen(
      drawingControllerProvider.select((c) => c.suppressesMapContextTaps),
      (prev, next) {
        _syncLongPressHint();
      },
    );
    ref.listen<bool>(mapLongPressHandEnabledProvider, (prev, next) {
      _syncLongPressHint();
    });
  }

  void _listenVisitCheckInMapFocusRequests() {
    ref.listen<VisitCheckInMapFocusRequest?>(
      visitCheckInMapFocusRequestProvider,
      (previous, next) {
        if (next == null) return;
        unawaited(_applyVisitCheckInMapFocus(next));
      },
    );
  }

  Future<void> _applyVisitCheckInMapFocus(
    VisitCheckInMapFocusRequest request,
  ) async {
    final outcome = await applyVisitCheckInMapFocusRequest(
      ref: ref,
      mapController: _mapController,
      request: request,
    );
    ref.read(visitCheckInMapFocusRequestProvider.notifier).state = null;
    if (!mounted) return;
    if (outcome == VisitCheckInMapFocusOutcome.noGeometry) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            visitCheckInNoGeometryMessage(request),
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.black.withValues(alpha: 0.82),
          duration: const Duration(seconds: 2),
        ),
      );
    } else if (outcome == VisitCheckInMapFocusOutcome.missingFarmOrField) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Selecione um produtor.',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Colors.black.withValues(alpha: 0.82),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _scheduleMapFirstQueryHandling(Uri uri) {
    final key = uri.toString();
    if (_handledMapFirstUri == key) return;
    _handledMapFirstUri = key;
    final drawingId = uri.queryParameters['drawingId'];
    final storyReturn = ref.read(storyReturnPointProvider);
    final explicit =
        storyReturn != null ||
        (drawingId != null && drawingId.isNotEmpty) ||
        uri.queryParameters['modo'] == 'foco' ||
        uri.queryParameters['modo'] == 'vinculo';
    _restoreSessionCameraOnBoot = armMapSessionCameraRestoreIfNeeded(
      ref: ref,
      uri: uri,
      hasStoryReturn: storyReturn != null,
    );
    ref.read(explicitMapCameraIntentProvider).armed =
        explicit || _restoreSessionCameraOnBoot;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (storyReturn != null) {
        ref.read(storyReturnPointProvider.notifier).state = null;
        // Rota com destino próprio vence a volta da story.
        if (uri.queryParameters.isEmpty) {
          _focusCoordinateFromQuery(storyReturn, showMarker: false);
          return;
        }
      }
      MapFirstQueryHandler.handle(
        uri: uri,
        ref: ref,
        setSheetState: _setSheetState,
        openMapMark: _openMapMarkAtCurrentGps,
        focusDrawing: _focusDrawingFromQuery,
        focusCoordinate: _focusCoordinateFromQuery,
        focusLinkedField: _focusLinkedFieldFromQuery,
      );
    });
  }

  void _releaseExplicitCameraIntentAndApplyGps() {
    ref.read(explicitMapCameraIntentProvider).armed = false;
    _applyInitialViewport();
  }

  Future<void> _focusDrawingFromQuery(
    String drawingId, {
    required bool edit,
    bool union = false,
    bool ferramentasCompleto = false,
    int attempt = 0,
  }) async {
    if (!ref.read(mapReadyStateProvider)) {
      if (attempt >= 20) {
        AppLogger.warning(
          'Mapa não ficou pronto para focar drawing da rota: $drawingId',
          tag: 'PrivateMap',
        );
        _releaseExplicitCameraIntentAndApplyGps();
        return;
      }
      Future<void>.delayed(const Duration(milliseconds: 50), () {
        if (!mounted) return;
        _focusDrawingFromQuery(
          drawingId,
          edit: edit,
          union: union,
          ferramentasCompleto: ferramentasCompleto,
          attempt: attempt + 1,
        );
      });
      return;
    }

    final controller = ref.read(drawingControllerProvider);
    await controller.loadFeatures();
    if (!mounted) return;

    final resolvedId =
        await ref
            .read(drawingVisibleFieldResolverProvider)
            .resolveVisibleFieldId(drawingId) ??
        drawingId;

    DrawingFeature? feature;
    for (final item in controller.features) {
      if (item.id == resolvedId) {
        feature = item;
        break;
      }
    }

    if (feature == null) {
      AppLogger.warning(
        'Drawing informado na rota não foi encontrado: $drawingId',
        tag: 'PrivateMap',
      );
      _releaseExplicitCameraIntentAndApplyGps();
      return;
    }

    controller.selectFeature(
      feature,
      actionsMode: ferramentasCompleto
          ? DrawingFeatureActionsMode.full
          : DrawingFeatureActionsMode.compact,
    );
    final focused = MapViewportController.focusDrawingFeature(
      mapController: _mapController,
      feature: feature,
    );
    if (focused) {
      ref.read(viewportStateProvider.notifier).state =
          InitialViewportState.applied;
    } else {
      _releaseExplicitCameraIntentAndApplyGps();
    }

    if (edit) {
      controller.startEditMode();
      return;
    }

    if (union) {
      controller.startUnionMode();
    }

    if (shouldOpenDrawSheetOnDrawingFocus(
      edit: edit,
      union: union,
      ferramentasCompleto: ferramentasCompleto,
    )) {
      _setSheetState(
        const MapSheetState(type: MapSheetType.draw),
        union ? 'query_param_modo_uniao_drawing' : 'query_param_focus_drawing',
      );
    } else {
      _setSheetState(null, 'query_param_focus_drawing_compact');
    }
  }

  Future<void> _focusLinkedFieldFromQuery(
    String fieldId, {
    int attempt = 0,
  }) async {
    if (!ref.read(mapReadyStateProvider)) {
      if (attempt >= 20) {
        AppLogger.warning(
          'Mapa não ficou pronto para o talhão do vínculo: $fieldId',
          tag: 'PrivateMap',
        );
        _releaseExplicitCameraIntentAndApplyGps();
        return;
      }
      Future<void>.delayed(const Duration(milliseconds: 50), () {
        if (!mounted) return;
        _focusLinkedFieldFromQuery(fieldId, attempt: attempt + 1);
      });
      return;
    }

    final selected = await selectLinkedFieldOnMap(
      ref: ref,
      mapController: _mapController,
      fieldId: fieldId,
    );
    if (!mounted) return;
    if (!selected) {
      AppLogger.warning(
        'Talhão do vínculo não encontrado na rota: $fieldId',
        tag: 'PrivateMap',
      );
      _releaseExplicitCameraIntentAndApplyGps();
      return;
    }
    _setSheetState(null, 'query_param_vinculo');
  }

  void _focusCoordinateFromQuery(
    LatLng point, {
    int attempt = 0,
    bool showMarker = true,
  }) {
    if (!ref.read(mapReadyStateProvider)) {
      if (attempt >= 20) {
        AppLogger.warning(
          'Mapa não ficou pronto para focar coordenada da rota',
          tag: 'PrivateMap',
        );
        _releaseExplicitCameraIntentAndApplyGps();
        return;
      }
      Future<void>.delayed(const Duration(milliseconds: 50), () {
        if (!mounted) return;
        _focusCoordinateFromQuery(
          point,
          attempt: attempt + 1,
          showMarker: showMarker,
        );
      });
      return;
    }

    unawaited(MapCameraEase.move(_mapController, to: point, zoom: 17.0));
    if (showMarker) {
      ref.read(destinationCoordinateMarkerProvider.notifier).state = point;
    }
    HapticFeedback.lightImpact();
    ref.read(viewportStateProvider.notifier).state =
        InitialViewportState.applied;
  }

  @override
  void dispose() {
    _longPressHintTimer?.cancel();
    // 🔧 LIFECYCLE EXPLÍCITO: Reset do DrawingController ao sair da tela
    // Provider SEM autoDispose → controle manual obrigatório
    // cancelOperation() limpa: estado, geometria, pontos, preview e volta para idle
    //
    // 🛡 ADR-008: ref é invalidado em deactivate() (antes de dispose()).
    // Usar referência cacheada em _drawingController, capturada no build().
    // NUNCA usar ref.read() aqui — causa BadState crash.
    _drawingController?.cancelOperation(notify: false);
    MapLocationHandler.stopFollowing(mapController: _mapController);
    MapCameraSnapshotThrottle.cancel();
    MapCameraEase.cancel();
    final sessionContainer = _sessionCameraContainer;
    if (sessionContainer != null) {
      saveMapSessionCameraOnLeave(
        container: sessionContainer,
        mapController: _mapController,
        restoredThisBoot: _restoreSessionCameraOnBoot,
      );
    }

    super.dispose();
  }

  // 🔎 INSTRUMENTATION: Rastrear quem altera o estado
  void _setSheetState(MapSheetState? state, String reason) {
    final currentSheet = ref.read(mapSheetStateProvider);
    AppLogger.debug(
      'SHEET CHANGE | old=${currentSheet?.type} | new=${state?.type} | reason=$reason',
      tag: 'PrivateMap',
    );

    final modalOpen = ref.read(isModalOpenProvider);
    final isStackSheet =
        state != null &&
        (state.type == MapSheetType.draw ||
            state.type == MapSheetType.occurrences);
    final sameModalAlreadyOpen =
        modalOpen &&
        !isStackSheet &&
        state != null &&
        currentSheet?.type == state.type;

    // Já há modal do mesmo tipo — só atualiza estado (evita pop+reopen flash).
    if (sameModalAlreadyOpen) {
      ref.read(mapSheetStateProvider.notifier).state = state;
      return;
    }

    // 🐛 BUGFIX: Fechar modal branco (layers/checkIn) antes de renderizar
    // sheet escuro no Stack. Sem isso, o modal fica vivo atrás e reaparece
    // ao fechar o MapBottomSheet. Padrão idêntico ao onTabSelected do orchestrator.
    // R-1: rootNavigator: false garante que o pop nunca escala até o GoRouter raiz,
    // mesmo se isModalOpenProvider dessincronizar por swipe dismiss.
    if (modalOpen && context.mounted) {
      Navigator.of(context, rootNavigator: false).pop();
      ref.read(modalGenerationProvider.notifier).state++;
      ref.read(isModalOpenProvider.notifier).state = false;
    }

    ref.read(mapSheetStateProvider.notifier).state = state;

    // 🔧 MODAL: draw e occurrences permanecem no Stack;
    // demais tipos abrem como sheet modal padronizado
    if (state == null || isStackSheet) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openSheetAsModal(context, state);
    });
  }

  void _setModalOpen(bool value) {
    if (!mounted) return;
    ref.read(isModalOpenProvider.notifier).state = value;
  }

  void _showLongPressOccupiedFeedback() {
    if (!mounted) return;
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(kMapLongPressOccupiedFeedbackMessage),
        duration: Duration(seconds: 2),
      ),
    );
  }

  // ── _handleMapLongPress ── abre ações rápidas em área vazia ─────────────
  void _handleMapLongPress(TapPosition tapPos, LatLng latLng) {
    if (ref.read(drawingControllerProvider).suppressesMapContextTaps) return;
    if (_actionsSheetOpen) return;
    if (!ref.read(mapReadyStateProvider)) return;
    if (_isPinHit(latLng)) {
      _showLongPressOccupiedFeedback();
      return;
    }

    HapticFeedback.mediumImpact();
    MapLongPressHintHistory(
      ref.read(preferencesServiceProvider),
    ).recordUsed(DateTime.now());
    _openMapMarkSheet(latLng);
  }

  /// Editar case pediu o desenho do campo de teste: arma o polígono e guarda
  /// o case para vincular o desenho quando você salvar.
  void _consumeCampoTesteEdicaoPedido() {
    final pedido = ref.read(campoTesteEdicaoPedidoProvider);
    if (pedido == null || !mounted) return;
    ref.read(campoTesteEdicaoPedidoProvider.notifier).state = null;
    final posicao = LatLng(pedido.lat, pedido.lng);
    ref
        .read(campoTesteCaseResumeProvider.notifier)
        .state = CampoTesteCaseResume(
      kind: pedido.tipo == CaseTipo.resultado
          ? CampoTesteCaseKind.resultado
          : CampoTesteCaseKind.avaliacao,
      fallbackPosition: posicao,
      editCaseId: pedido.caseId,
    );
    _mapController.move(posicao, 17);
    unawaited(MapSheetController.armCampoTeste(context, ref, _setSheetState));
  }

  /// Desenho salvo para um case existente: vincula e reabre o Editar case.
  Future<void> _vincularCampoTesteAoCase(CampoTesteCaseOpenRequest r) async {
    final caseId = r.editCaseId!;
    final vinculado = await ref
        .read(marketingCasesProvider.notifier)
        .vincularCampoTeste(caseId, r.seed);
    if (!mounted) return;
    if (!vinculado) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não encontrei o case para vincular.')),
      );
      return;
    }
    await ref
        .read(marketingCaseReportsLookupProvider)
        .showEditSheet(context, caseId);
  }

  void _openMapMarkSheet(
    LatLng latLng, {
    MapMarkKind? initialKind,
    CampoTesteCaseSeed? campoTeste,
  }) {
    if (_actionsSheetOpen) return;
    setState(() => _actionsSheetOpen = true);
    _syncLongPressHint();
    MapMarkSheet.show(
      context: context,
      ref: ref,
      position: latLng,
      initialKind: initialKind,
      campoTeste: campoTeste,
    ).whenComplete(() {
      if (!mounted) return;
      setState(() => _actionsSheetOpen = false);
      _syncLongPressHint();
    });
  }

  Future<void> _openMapMarkAtCurrentGps() async {
    final locationService = LocationService();
    final isAvailable = await locationService.checkAvailability();
    final fix = isAvailable ? await locationService.getCurrentPosition() : null;
    if (!mounted) return;
    if (fix == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não achamos sua posição. Confira se o GPS está ligado.',
          ),
        ),
      );
      return;
    }
    _openMapMarkSheet(LatLng(fix.position.latitude, fix.position.longitude));
  }

  bool _isPinHit(LatLng point) {
    if (!ref.read(mapReadyStateProvider)) return false;

    final pinPoints = <LatLng>[];

    final occurrences =
        ref.read(occurrencesListProvider).valueOrNull ?? const [];
    for (final occurrence in occurrences) {
      final lat = occurrence.lat;
      final lng = occurrence.long;
      if (lat == null || lng == null) continue;
      pinPoints.add(LatLng(lat, lng));
    }

    final cases = ref.read(publishedCasesProvider);
    for (final mCase in cases) {
      pinPoints.add(LatLng(mCase.lat, mCase.lng));
    }

    final publications =
        ref.read(publicacoesDataProvider).valueOrNull ?? const [];
    for (final pub in publications) {
      pinPoints.add(LatLng(pub.latitude, pub.longitude));
    }

    return isMapPinHit(
      point: point,
      camera: _mapController.camera,
      pinPoints: pinPoints,
    );
  }

  // ── _openSheetAsModal ── delegate ADR-031 F4 ───────────────────────────
  void _openSheetAsModal(BuildContext ctx, MapSheetState state) {
    MapSheetController.openSheet(
      ctx,
      ref,
      state,
      _armOccurrenceMode,
      _setSheetState,
      _setModalOpen,
    );
  }

  // ── _finishDrawing ─────────────────────────────────────────────────────
  Future<void> _finishDrawing() async {
    final controller = ref.read(drawingControllerProvider);
    if (controller.currentState != DrawingState.drawing) return;
    if (!controller.canFinishDrawing || controller.liveGeometry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(controller.finishDrawingHint),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    controller.completeDrawing();
    if (controller.currentState != DrawingState.reviewing) {
      final warning = controller.intersectionWarningMessage;
      if (warning != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(warning),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }
    _setSheetState(
      const MapSheetState(type: MapSheetType.draw),
      'FinishDrawing: Opening draw review sheet',
    );
  }

  // ── _toggleDrawMode ── delegate ADR-031 F4 ────────────────────────────
  void _toggleDrawMode() {
    MapSheetController.toggleDrawMode(context, ref, _setSheetState);
  }

  // HARDENING DEFINITIVO: Máquina de Decisão de Viewport
  // Determinístico. Idempotente. Sem race loops.
  // ADR-030 F6: lógica extraída para MapViewportController
  void _applyInitialViewport() async {
    await MapViewportController.apply(
      ref: ref,
      mapController: _mapController,
      isMapReady: ref.read(mapReadyStateProvider),
      isMounted: mounted,
    );
  }

  Future<void> _requestLocationPermission({bool centerOnUser = true}) async {
    await MapLocationHandler.requestPermission(
      ref: ref,
      context: context,
      mapController: _mapController,
      isMapReady: ref.read(mapReadyStateProvider),
      centerOnUser: centerOnUser,
    );
  }

  void _centerOnUser() async {
    await MapLocationHandler.centerOnUser(
      ref: ref,
      context: context,
      mapController: _mapController,
      isMapReady: ref.read(mapReadyStateProvider),
      locationMode: ref.read(mapLocationModeProvider),
    );
  }

  void _handleLocationModeChanged(MapLocationMode mode) {
    switch (mode) {
      case MapLocationMode.idle:
        MapLocationHandler.stopFollowing(mapController: _mapController);
        break;
      case MapLocationMode.following:
      case MapLocationMode.northLocked:
        MapLocationHandler.startFollowing(
          mode: mode,
          locationStream: LocationService().locationStream,
          mapController: _mapController,
          isMapReady: ref.read(mapReadyStateProvider),
        );
        break;
    }
  }

  void _armOccurrenceMode() {
    // FIX 1: Entrar em modo seleção — usuário toca no mapa para capturar LatLng
    final drawCtrl = ref.read(drawingControllerProvider);
    if (drawCtrl.currentState == DrawingState.drawing ||
        drawCtrl.currentState == DrawingState.armed) {
      drawCtrl.cancelOperation();
    }
    ref.read(armedModeProvider.notifier).state = ArmedMode.occurrences;
    HapticFeedback.lightImpact();
    // Feedback visual: ArmedModeBanner (glass) — sem snackbar duplicado.
  }

  void _armAreaVisitadaMode() {
    final drawCtrl = ref.read(drawingControllerProvider);
    if (drawCtrl.currentState == DrawingState.drawing ||
        drawCtrl.currentState == DrawingState.armed) {
      drawCtrl.cancelOperation();
    }
    ref.read(armedModeProvider.notifier).state = ArmedMode.areaVisitada;
    HapticFeedback.lightImpact();
  }

  Future<void> _dropAreaVisitadaPin(double lat, double lng) async {
    if (!mounted) return;
    await ref
        .read(occurrenceControllerProvider)
        .createOccurrence(
          type: 'Média',
          description: '',
          clientId: null,
          lat: lat,
          long: lng,
          category: occ.kOccurrenceAreaVisitadaCategory,
          status: 'draft',
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Local marcado com sucesso'),
        backgroundColor: PremiumTokens.brandGreen,
      ),
    );
  }

  Future<void> _downloadOfflineArea() async {
    final isOnline = ref.read(isOnlineProvider).asData?.value ?? false;
    if (!isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sem internet. Volte para uma área já baixada ou conecte-se para baixar a região visível.',
          ),
        ),
      );
      return;
    }

    final params = await showMapOfflineDownloadSheet(context);
    if (!mounted || params == null) return;

    final minZoom = params.minZoom;
    final maxZoom = params.maxZoom;
    final bounds = _mapController.camera.visibleBounds;
    final south = bounds.south;
    final north = bounds.north;
    final west = bounds.west;
    final east = bounds.east;

    final activeLayer = ref.read(activeLayerProvider);
    final tileConfig = MapConfig.tileConfigForVisibleLayer(
      activeLayer,
      satelliteLabelsEnabled: ref.read(mapSatelliteLabelsEnabledProvider),
    );
    final cacheService = ref.read(offlineTileCacheServiceProvider);
    final layerKey = cacheService.layerKeyFromTemplate(tileConfig.urlTemplate);
    late final int estimatedTiles;
    try {
      estimatedTiles = cacheService.estimateTileCount(
        south: south,
        west: west,
        north: north,
        east: east,
        minZoom: minZoom,
        maxZoom: maxZoom,
      );
      if (estimatedTiles > OfflineTileCacheService.maxTileDownloadCount) {
        throw OfflineTileCacheException(
          'Área excede o limite de '
          '${OfflineTileCacheService.maxTileDownloadCount} tiles '
          '($estimatedTiles solicitados). Reduza o zoom máximo ou aproxime o mapa.',
        );
      }
    } on OfflineTileCacheException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }

    bool cancelRequested = false;
    final progress = ValueNotifier(
      OfflinePrefetchProgress(
        total: estimatedTiles,
        processed: 0,
        downloaded: 0,
        skipped: 0,
        failed: 0,
      ),
    );

    final coverageQuery = OfflineCoverageQuery(
      layerKey: layerKey,
      lat: _mapController.camera.center.latitude,
      lng: _mapController.camera.center.longitude,
      south: south,
      west: west,
      north: north,
      east: east,
      zoom: _mapController.camera.zoom.round(),
    );
    final hasExistingCoverage = await ref.read(
      offlineCoverageProvider(coverageQuery).future,
    );
    OfflineMapAreaConfig? existingCoveringArea;
    if (hasExistingCoverage) {
      for (final area in ref.read(offlineMapAreasProvider)) {
        if (area.layerKey == layerKey &&
            area.covers(
              layerKey: layerKey,
              lat: coverageQuery.lat,
              lng: coverageQuery.lng,
              zoom: coverageQuery.zoom.toDouble(),
            )) {
          existingCoveringArea = area;
          break;
        }
      }
    }
    final forceRefresh = hasExistingCoverage;

    if (!mounted) {
      progress.dispose();
      return;
    }

    unawaited(
      showMapOfflineDownloadProgressSheet(
        context,
        progress: progress,
        onCancel: () => cancelRequested = true,
      ),
    );

    late final OfflinePrefetchResult result;
    try {
      result = await cacheService.prefetchArea(
        layerKey: layerKey,
        urlTemplate: tileConfig.urlTemplate,
        subdomains: tileConfig.subdomains,
        south: south,
        west: west,
        north: north,
        east: east,
        minZoom: minZoom,
        maxZoom: maxZoom,
        headers: {'User-Agent': MapConfig.userAgent},
        onProgress: (value) => progress.value = value,
        shouldCancel: () => cancelRequested,
        forceRefresh: forceRefresh,
      );
    } on OfflineTileCacheException catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: false).pop();
      progress.dispose();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (mounted) Navigator.of(context, rootNavigator: false).pop();
    progress.dispose();
    if (!mounted) return;
    if (!result.isComplete) {
      final message = result.cancelled
          ? 'Download offline cancelado.'
          : 'Download incompleto: ${result.failed} tile(s) falharam. Tente novamente.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }

    final refreshedCreatedAt =
        existingCoveringArea == null || result.downloaded > 0
        ? DateTime.now()
        : existingCoveringArea.createdAt;

    ref
        .read(offlineMapAreasProvider.notifier)
        .updateArea(
          existingCoveringArea != null
              ? existingCoveringArea.mergeWithViewport(
                  south: south,
                  west: west,
                  north: north,
                  east: east,
                  minZoom: minZoom.toDouble(),
                  maxZoom: maxZoom.toDouble(),
                  createdAt: refreshedCreatedAt,
                )
              : OfflineMapAreaConfig(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  layerKey: layerKey,
                  south: south,
                  west: west,
                  north: north,
                  east: east,
                  minZoom: minZoom.toDouble(),
                  maxZoom: maxZoom.toDouble(),
                  createdAt: refreshedCreatedAt,
                ),
        );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Área offline baixada: ${result.downloaded} tile(s) novo(s), '
          '${result.skipped} já existente(s)'
          ' (${south.toStringAsFixed(4)},${west.toStringAsFixed(4)})'
          ' → (${north.toStringAsFixed(4)},${east.toStringAsFixed(4)})',
        ),
      ),
    );
  }

  void _openOccurrenceSheet(
    double lat,
    double lng, {
    String? initialOccurrenceCategory,
  }) async {
    // 🛡 CONSOLIDATION: Redirect to MapBottomSheet
    if (!mounted) return;

    final occurrenceLocation = LatLng(lat, lng);

    // O ponto precisa existir antes do sheet para evitar o primeiro frame em 0,0.
    ref.read(pendingOccurrenceLocationProvider.notifier).state =
        occurrenceLocation;

    // Usando setter instrumentado
    _setSheetState(
      MapSheetState(
        type: MapSheetType.occurrences,
        isCreatingOccurrence: true,
        initialOccurrenceCategory: initialOccurrenceCategory,
      ),
      initialOccurrenceCategory == occ.kOccurrenceAreaVisitadaCategory
          ? 'OpenOccurrenceSheet (Área Visitada)'
          : 'OpenOccurrenceSheet (Create Mode)',
    );
  }

  // Feedback visual de armed modes: ArmedModeBanner (glass).

  Future<void> _handleOccurrencePinTap(occ.Occurrence pin) async {
    if (!mounted) return;
    if (ref.read(drawingControllerProvider).suppressesMapContextTaps) return;
    // Pin do vínculo é resumido: o registro salvo no aparelho tem foto,
    // talhão e andamento.
    var occurrence = pin;
    if (pin.cachedByUserId != null) {
      try {
        final stored = await loadLiveOccurrence(
          ref.read(occurrenceRepositoryProvider),
          pin,
        );
        if (!isOccurrenceDeleted(stored)) occurrence = stored;
      } catch (e, st) {
        AppLogger.warning(
          'Falha ao recarregar ocorrência ${pin.id} do cache; abrindo pin resumido\n$st',
          tag: 'PrivateMap',
          error: e,
        );
      }
      if (!mounted) return;
    }
    // Pins de grupos diferentes no mesmo ponto ficam empilhados e o de cima
    // esconde os outros: pergunta qual abrir.
    final hidden = ref.read(hiddenOccurrencesProvider);
    final atPoint = occurrencesAtSamePoint(occurrence, [
      for (final o
          in ref.read(occurrencesListProvider).valueOrNull ??
              const <occ.Occurrence>[])
        if (!hidden.contains(occurrenceSourceId(o.id))) o,
    ]);
    if (atPoint.length > 1) {
      await OccurrenceSamePointSheet.show(
        context,
        occurrences: atPoint,
        onSelected: _openOccurrenceDetail,
      );
      return;
    }
    _openOccurrenceDetail(occurrence);
  }

  void _openOccurrenceDetail(occ.Occurrence occurrence) {
    if (!mounted) return;
    OccurrenceDetailSheet.show(
      context,
      occurrence,
      allowPinCorrection: true,
      onExportLocation: (ctx, o) {
        final c = o.getCoordinates();
        if (c == null) return Future.value();
        return LocationExportBottomSheet.show(
          context: ctx,
          latitude: c['lat']!,
          longitude: c['long']!,
          label: 'Área Visitada',
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // 🛡 LIFECYCLE: Cachear referência do DrawingController para uso
    // seguro no dispose() — ref é invalidado antes de dispose() ser chamado.
    _drawingController = ref.read(drawingControllerProvider);
    _sessionCameraContainer = ProviderScope.containerOf(context, listen: false);
    _scheduleMapFirstQueryHandling(GoRouterState.of(context).uri);
    _listenLongPressHintLifecycle();
    _listenVisitCheckInMapFocusRequests();
    ref.listen<int>(drawingSyncQuotaOmittedProvider, (previous, next) {
      if (next <= 0 || !context.mounted) return;
      final effectivePlan = DrawingSyncQuotaAdapter.resolveEffectivePlan(
        planWithAdmin: ref.read(userPlanWithAdminProvider).valueOrNull,
        planoAtivo: ref.read(planoAtivoProvider).valueOrNull,
        user: Supabase.instance.client.auth.currentUser,
      );
      if (effectivePlan != null &&
          effectivePlan.limiteTalhoesSincronizados == null) {
        ref.read(drawingSyncQuotaOmittedProvider.notifier).state = 0;
        return;
      }
      showDrawingSyncQuotaLimitSnackBar(
        context,
        omittedCount: next,
        onVerPlanos: () => context.go(AppRoutes.meuPlano),
      );
      ref.read(drawingSyncQuotaOmittedProvider.notifier).state = 0;
    });
    ref.listen<String?>(drawingDuplicateStackNoticeProvider, (previous, next) {
      if (next == null || next.isEmpty || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next)));
      ref.read(drawingDuplicateStackNoticeProvider.notifier).state = null;
    });

    // ADR-032 F3: Build orchestrado por MapBuildOrchestrator.
    // Todo o conteúdo do Stack (canvas, layers, overlays, controls, sheet)
    // vive em map/widgets/map_build_orchestrator.dart.
    final pinCorrectionActive =
        ref.watch(pinPositionCorrectionProvider) != null;

    ref.listen(campoTesteEdicaoPedidoProvider, (previous, next) {
      if (next == null) return;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _consumeCampoTesteEdicaoPedido(),
      );
    });

    ref.listen(campoTesteCaseOpenRequestProvider, (previous, next) {
      if (next == null) return;
      final request = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(campoTesteCaseOpenRequestProvider) != request) return;
        ref.read(campoTesteCaseOpenRequestProvider.notifier).state = null;
        if (request.editCaseId != null) {
          unawaited(_vincularCampoTesteAoCase(request));
          return;
        }
        _openMapMarkSheet(
          request.position,
          initialKind: request.kind == CampoTesteCaseKind.resultado
              ? MapMarkKind.resultado
              : MapMarkKind.antesDepois,
          campoTeste: request.seed,
        );
      });
    });

    ref.listen<PinPositionCorrectionSession?>(pinPositionCorrectionProvider, (
      previous,
      next,
    ) {
      if (next == null || previous != null) return;
      final zoom = _mapController.camera.zoom;
      unawaited(
        MapCameraEase.move(
          _mapController,
          to: next.current,
          zoom: zoom < 16 ? 17.0 : zoom,
        ),
      );
    });

    return PopScope(
      canPop: !pinCorrectionActive,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && ref.read(pinPositionCorrectionProvider) != null) {
          ref.cancelPinCorrection();
        }
      },
      child: MapBuildOrchestrator(
        mapController: _mapController,
        setSheetState: _setSheetState,
        openOccurrenceSheet: _openOccurrenceSheet,
        dropAreaVisitadaPin: _dropAreaVisitadaPin,
        onAreaVisitada: _armAreaVisitadaMode,
        handleMapLongPress: _handleMapLongPress,
        onMapUserInteraction: _hideLongPressHint,
        finishDrawing: _finishDrawing,
        toggleDrawMode: _toggleDrawMode,
        centerOnUser: _centerOnUser,
        onLocationModeChanged: _handleLocationModeChanged,
        stopFollowing: () =>
            MapLocationHandler.stopFollowing(mapController: _mapController),
        handleOccurrencePinTap: _handleOccurrencePinTap,
        applyInitialViewport: _applyInitialViewport,
        downloadOfflineArea: _downloadOfflineArea,
        absorbMapPointers: _actionsSheetOpen,
        showLongPressHint: _showLongPressHint,
      ),
    );
  }
}
