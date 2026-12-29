import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart' show MapCamera;
import 'package:latlong2/latlong.dart';
import '../../domain/drawing_duplicate_stack_notice.dart';
import '../../domain/drawing_geometry_identity.dart';
import '../../domain/drawing_visible_field_id.dart';
import '../../domain/models/drawing_models.dart';
import '../../domain/drawing_utils.dart';
import '../../domain/drawing_state.dart';
import '../../domain/drawing_feature_actions_mode.dart';
import '../../domain/drawing_history.dart';
import '../../data/repositories/drawing_repository.dart';
import '../../data/data_sources/drawing_sync_service.dart'
    show DrawingSyncResult;
// ─── Services puros (Sprint 1 — delegação de lógica de negócio) ───────────────
import '../../domain/services/drawing_feature_crud_service.dart';
import '../../domain/services/drawing_vertex_edit_service.dart';
import '../../domain/services/drawing_boolean_ops_service.dart';
import '../../domain/services/drawing_import_service.dart';
import '../../domain/services/gps_tracking_service.dart';
import '../../infra/file_picker/file_picker_adapter.dart';
import 'drawing_boolean_ops_orchestrator.dart';
import 'drawing_gps_orchestrator.dart';
import 'drawing_import_orchestrator.dart';
import '../widgets/vertex_handle_drag_preview.dart';
// ─────────────────────────────────────────────────────────────────────────────
import '../../../../core/utils/app_logger.dart';

part 'drawing_controller_vertex.dart';
part 'drawing_controller_sketch.dart';

/// Talhão efêmero em recorte durante sketch de polígono novo (antes de salvar).
@visibleForTesting
const String kSketchHoleCutFeatureId = '__sketch_hole_cut__';

/// Controller de orquestração do módulo Drawing.
///
/// Responsabilidades únicas (após refatoração Sprint 1):
/// - Gerenciar estado de interação (DrawingStateMachine + DrawingInteraction)
/// - Orquestrar chamadas para os services puros
/// - Notificar UI via ChangeNotifier
/// - Persistir via DrawingRepository
///
/// Lógica de negócio DELEGADA para:
/// - DrawingFeatureCrudService   → CRUD e versionamento
/// - DrawingVertexEditService    → edição de vértices
/// - DrawingBooleanOpsService    → operações booleanas
/// - DrawingImportService        → importação KML/KMZ
class DrawingController extends ChangeNotifier {
  /// Ponte para as extensões em `part` files (sketch/vertex):
  /// `notifyListeners` é @protected/@visibleForTesting e o analyzer não
  /// reconhece extensões como "dentro" da classe.
  void _notify() => notifyListeners();

  final DrawingRepository _repository;
  final DrawingStateMachine _stateMachine = DrawingStateMachine();
  late final Future<void> Function(String clienteId, double totalAreaHa)
  _onClientAreaUpdate;
  final void Function(int quotaOmitted)? _onSyncQuotaOmitted;
  final void Function(String? notice)? _onDuplicateStackNotice;

  // Services puros — injectáveis para testes
  final DrawingFeatureCrudService _crudService;
  final DrawingVertexEditService _vertexService;
  final DrawingBooleanOpsService _booleanOpsService;
  final DrawingImportService _importService;
  final GpsTrackingService _gpsTrackingService;
  late final DrawingBooleanOpsOrchestrator _booleanOpsOrchestrator;
  late final DrawingImportOrchestrator _importOrchestrator;
  late final DrawingGpsOrchestrator _gpsOrchestrator;

  DrawingController({
    DrawingRepository? repository,
    DrawingFeatureCrudService? crudService,
    DrawingVertexEditService? vertexService,
    DrawingBooleanOpsService? booleanOpsService,
    DrawingImportService? importService,
    GpsTrackingService? gpsTrackingService,
    Future<void> Function(String clienteId, double totalAreaHa)?
    onClientAreaUpdate,
    void Function(int quotaOmitted)? onSyncQuotaOmitted,
    void Function(String? notice)? onDuplicateStackNotice,
  }) : _repository = repository ?? DrawingRepository(),
       _onSyncQuotaOmitted = onSyncQuotaOmitted,
       _onDuplicateStackNotice = onDuplicateStackNotice,
       _crudService = crudService ?? const DrawingFeatureCrudService(),
       _vertexService = vertexService ?? const DrawingVertexEditService(),
       _booleanOpsService =
           booleanOpsService ?? const DrawingBooleanOpsService(),
       _importService =
           importService ?? const DrawingImportService(FilePickerAdapter()),
       _gpsTrackingService = gpsTrackingService ?? const GpsTrackingService() {
    _onClientAreaUpdate =
        onClientAreaUpdate ??
        ((clienteId, totalAreaHa) =>
            _repository.updateClientAreaTotal(clienteId, totalAreaHa));

    _importOrchestrator = DrawingImportOrchestrator(
      importService: _importService,
      setSelectedFeature: (feature) => _selectedFeature = feature,
      setInteractionMode: (interaction) => _interactionMode = interaction,
      setErrorMessage: (message) => _errorMessage = message,
      getPreviewGeometry: () => _previewGeometry,
      setPreviewGeometry: (geometry) => _previewGeometry = geometry,
      validateGeometry: validateGeometry,
      getValidationResult: () => _validationResult,
      finalizeGeometry: _booleanOpsService.finalizeResult,
      startImportPreviewState: _stateMachine.startImportPreview,
      confirmImportState: _stateMachine.confirmImport,
      notifyHost: notifyListeners,
    );

    _booleanOpsOrchestrator = DrawingBooleanOpsOrchestrator(
      booleanOpsService: _booleanOpsService,
      getSelectedFeature: () => _selectedFeature,
      getInteractionMode: () => _interactionMode,
      setInteractionMode: (interaction) => _interactionMode = interaction,
      getPreviewGeometry: () => _previewGeometry,
      setPreviewGeometry: (geometry) => _previewGeometry = geometry,
      setErrorMessage: (message) => _errorMessage = message,
      validateGeometry: validateGeometry,
      getValidationResult: () => _validationResult,
      startBooleanOperationState: _stateMachine.startBooleanOperation,
      selectFeature: selectFeature,
      applyResultToSelectedFeature: (geometry) {
        if (_selectedFeature == null) return;
        updateFeature(
          _selectedFeature!.id,
          newGeometry: geometry,
          editorId: 'sistema',
          editorType: AuthorType.sistema,
        );
      },
      cancelOperation: cancelOperation,
      notifyHost: notifyListeners,
    );

    _gpsOrchestrator = DrawingGpsOrchestrator(
      gpsTrackingService: _gpsTrackingService,
      isDisposed: () => _isDisposed,
      currentState: () => _stateMachine.currentState,
      startGpsTrackingState: _stateMachine.startGpsTracking,
      finalizeGpsTrackingState: _stateMachine.finalizeGpsTracking,
      setErrorMessage: (message) => _errorMessage = message,
      setPreviewGeometry: (geometry) => _previewGeometry = geometry,
      setImportOrigin: _importOrchestrator.setPendingImportOrigin,
      notifyHost: notifyListeners,
    );
    loadFeatures();
  }

  bool _isDisposed = false;

  // ─── Debug Invariant ─────────────────────────────────────────────────────
  /// Verifica que SM state e _interactionMode não estão dessincronizados.
  ///
  /// Apenas chamado via [assert()] — executa somente em modo debug.
  /// Mapeia os pares SM↔interaction que DEVEM ser consistentes:
  ///   • editing          → DrawingInteraction.editing
  ///   • importPreview    → DrawingInteraction.importPreview
  ///   • booleanOperation → unionSelection | differenceSelection | intersectionSelection
  bool _stateVectorsAreConsistent() {
    if (_stateMachine.currentState == DrawingState.editing &&
        _interactionMode != DrawingInteraction.editing) {
      return false;
    }
    if (_stateMachine.currentState == DrawingState.importPreview &&
        _interactionMode != DrawingInteraction.importPreview) {
      return false;
    }
    // 🔧 FIX-AUDIT: booleanOperation exige um dos 3 modos de seleção booleana
    if (_stateMachine.currentState == DrawingState.booleanOperation &&
        _interactionMode != DrawingInteraction.unionSelection &&
        _interactionMode != DrawingInteraction.differenceSelection &&
        _interactionMode != DrawingInteraction.intersectionSelection) {
      return false;
    }
    return true;
  }
  // ─────────────────────────────────────────────────────────────────────────

  /// Vértices GPS aceitos durante rastreamento ativo.
  List<LatLng> get gpsVertices => _gpsOrchestrator.gpsVertices;

  /// Última precisão GPS recebida (metros).
  double get gpsLastAccuracyM => _gpsOrchestrator.gpsLastAccuracyM;

  /// Indica se o rastreamento GPS está pausado.
  bool get gpsIsPaused => _gpsOrchestrator.gpsIsPaused;

  /// Stream GPS encerrado com o traço aberto ainda no mapa.
  bool get gpsStoppedOpen => _gpsOrchestrator.gpsStoppedOpen;

  /// Qualidade atual do sinal GPS para o overlay.
  GpsQuality get gpsAccuracyQuality => _gpsOrchestrator.gpsAccuracyQuality;

  /// `true` enquanto o GPS Walk espera o GNSS firmar antes do primeiro vértice.
  bool get gpsWarmingUp => _gpsOrchestrator.gpsWarmingUp;

  @override
  void dispose() {
    if (_isDisposed) return; // 🔧 FIX-DRAW-FLOW-02: Permitir múltiplos dispose
    _isDisposed = true;
    _gpsOrchestrator.dispose();
    _validationDebounce?.cancel();
    _notifyThrottleTimer?.cancel();
    vertexDragPreview.dispose();
    super.dispose();
  }

  Future<void> loadFeatures() async {
    while (_geometryWriteBusy || _geometryWriteQueue.isNotEmpty) {
      final idle = _geometryWriteIdle ??= Completer<void>();
      await idle.future;
      if (_isDisposed) return;
    }
    if (_isDisposed) return;

    final loaded = await _repository.getAllFeatures();
    if (_isDisposed) return;
    final mirrors = await _repository.getActiveLinkedMirrors();
    if (_isDisposed) return;

    final collapsed = _collapseActiveVersions(loaded);
    for (final stale in collapsed.stale) {
      await _repository.saveFeature(stale);
    }
    if (_isDisposed) return;

    final ownedIds = {for (final feature in collapsed.kept) feature.id};
    final materialized = await _repository
        .loadMaterializedSharedSourceClientIds();
    if (_isDisposed) return;
    final mirrorIds = {for (final feature in mirrors) feature.id};
    _features = [
      ...collapsed.kept,
      for (final feature in mirrors)
        if (shouldKeepLinkedMirrorOnMap(
          mirrorId: feature.id,
          ownerIds: ownedIds,
          clienteId: feature.properties.clienteId,
          materializedSourceClientIds: materialized,
        ))
          feature,
      for (final feature in _features)
        if (feature.isLinkedMirror &&
            feature.properties.ativo &&
            shouldKeepLinkedMirrorOnMap(
              mirrorId: feature.id,
              ownerIds: ownedIds,
              clienteId: feature.properties.clienteId,
              materializedSourceClientIds: materialized,
            ) &&
            !mirrorIds.contains(feature.id))
          feature,
    ];
    _retargetSelectionAfterCollapse(loaded);
    _onDuplicateStackNotice?.call(buildDuplicateStackNotice(_features));
    notifyListeners();
  }

  /// Sincroniza features locais com o servidor remoto.
  ///
  /// Trata erros específicos de rede e timeout.
  /// Em caso de conflito, notifica o usuário para resolução manual.
  /// Retorna o resultado para a UI poder abrir [ConflictResolutionDialog].
  Future<DrawingSyncResult?> syncFeatures() async {
    if (_isDisposed) return null;

    try {
      final result = await _repository.sync();

      if (_isDisposed) return null;

      if (result.errors > 0) {
        // Soft error feedback
        _errorMessage =
            "Alguns itens não foram sincronizados. Verifique sua conexão.";
      }

      if (result.conflicts.isNotEmpty) {
        _errorMessage = "Conflito detectado — ação necessária";
      }

      if (result.quotaOmitted > 0) {
        _onSyncQuotaOmitted?.call(result.quotaOmitted);
      }

      await loadFeatures();
      return result;
    } on TimeoutException {
      if (_isDisposed) return null;
      _errorMessage = "Tempo esgotado. Verifique sua conexão.";
      if (kDebugMode) AppLogger.debug('Sync timeout', tag: 'DrawingController');
      notifyListeners();
      return null;
    } on SocketException {
      if (_isDisposed) return null;
      _errorMessage = "Sem conexão com a internet.";
      if (kDebugMode) {
        AppLogger.debug('No internet connection', tag: 'DrawingController');
      }
      notifyListeners();
      return null;
    } catch (e, stackTrace) {
      if (_isDisposed) return null;
      _errorMessage = "Erro na sincronização. Tente novamente.";
      if (kDebugMode) {
        AppLogger.error(
          'Sync error',
          tag: 'DrawingController',
          error: e,
          stackTrace: stackTrace,
        );
      }
      notifyListeners();
      return null;
    }
  }

  Future<void> resolveConflictUseLocal(String id) async {
    await _repository.resolveConflictUseLocal(id);
    await loadFeatures();
  }

  Future<void> resolveConflictUseRemote(DrawingFeature remote) async {
    await _repository.resolveConflictUseRemote(remote.id, remote);
    await loadFeatures();
  }

  // Persistence state
  List<DrawingFeature> _features = [];

  /// Geração da exclusão por id. O desfazer incrementa e o delete em voo
  /// desiste de gravar o túmulo se a geração mudou.
  final Map<String, int> _deleteGeneration = {};

  /// Serializa gravações de geometria: desativa a versão anterior e só então
  /// grava a nova. Evita duas versões ativas do mesmo talhão.
  bool _geometryWriteBusy = false;
  final List<void Function()> _geometryWriteQueue = [];
  Completer<void>? _geometryWriteIdle;

  // Interaction state
  DrawingFeature? _selectedFeature;

  /// Feature cujo anel interno está sendo desenhado. Não limpa a seleção.
  String? _holeCutFeatureId;

  /// Contorno externo guardado ao iniciar recorte em sketch de polígono novo.
  DrawingGeometry? _holeCutSketchBase;
  DrawingFeatureActionsMode _featureActionsMode =
      DrawingFeatureActionsMode.compact;
  bool _multiSelectEnabled = false;
  final Set<String> _selectedFeatureIds = <String>{};
  DrawingInteraction _interactionMode = DrawingInteraction.normal;
  DrawingGeometry? _previewGeometry; // Result preview
  DrawingGeometry? _reviewGeometrySnapshot;
  double _reviewAreaHa = 0.0;
  double _reviewPerimeterKm = 0.0;
  bool _isDirty = false;
  bool _isSnapping = false; // RT-DRAW-09 Feedback state
  final List<LatLng> _currentPoints = []; // Vértices — ferramenta polígono

  /// Sketch atual foi armado pela ferramenta Teste. O gesto é o do polígono.
  bool _sketchAsTest = false;
  final List<LatLng> _freehandPoints = []; // Trilha — ferramenta mão livre
  bool _freehandStrokeActive = false;
  LatLng? _pivotCenter;
  LatLng? _pivotPreviewEdge;
  bool _pivotRadiusFinalized = false;
  double? _pivotRadiusMeters;

  /// Exibe a cruz de mover pivô após toque dentro do círculo em sketch.
  bool _pivotAdjustUiVisible = false;
  bool _isPivotHandleDragging = false;

  /// Pivô em edição. Separado do sketch para não vazar no próximo desenho.
  LatLng? _editPivotCenter;
  LatLng? _editPivotEdge;
  double? _editPivotRadiusMeters;

  // Performance State
  bool _isHighComplexity = false;
  Timer? _validationDebounce;
  Timer? _notifyThrottleTimer;
  bool _isDraggingVertex = false; // RT-DRAW-DRAG
  int? _draggedVertexIndex;

  /// Vértice selecionado durante sketch de polígono (mid-draw).
  int? _selectedSketchVertexIndex;
  bool _isDraggingSketchVertex = false;

  /// Preview do arraste da gota. Não chama [notifyListeners].
  final VertexHandleDragPreview vertexDragPreview = VertexHandleDragPreview();

  /// Vértice selecionado durante edição de polígono (gota).
  int? _selectedEditRingIndex;
  int? _selectedEditPointIndex;
  static const int _complexityThreshold = 2000;
  static const int _validationDebounceMs = 300;
  static const int _notifyThrottleMs = 16;

  List<DrawingFeature> get features =>
      List.unmodifiable(_features.where((f) => f.properties.ativo));
  DrawingFeature? get selectedFeature => _selectedFeature;
  DrawingFeatureActionsMode get featureActionsMode => _featureActionsMode;
  bool get isMultiSelectEnabled => _multiSelectEnabled;
  Set<String> get selectedFeatureIds => Set.unmodifiable(_selectedFeatureIds);
  List<DrawingFeature> get selectedFeatures => features
      .where((f) => _selectedFeatureIds.contains(f.id))
      .toList(growable: false);
  bool get hasSelection =>
      _selectedFeature != null ||
      _selectedFeatureIds.isNotEmpty ||
      _multiSelectEnabled ||
      _stateMachine.currentState == DrawingState.selected;
  bool get isHighComplexity => _isHighComplexity;
  List<LatLng> get currentPoints => List.unmodifiable(_currentPoints);

  bool get isDraggingVertex => _isDraggingVertex;
  int? get draggedVertexIndex => _draggedVertexIndex;
  int? get selectedSketchVertexIndex => _selectedSketchVertexIndex;
  bool get isDraggingSketchVertex => _isDraggingSketchVertex;
  int? get selectedEditRingIndex => _selectedEditRingIndex;
  int? get selectedEditPointIndex => _selectedEditPointIndex;

  /// ⚡ COMPUTED PROPERTY: Evita cálculo no build()
  int get pendingSyncCount => _features
      .where((f) => f.properties.syncStatus != SyncStatus.synced)
      .length;

  // Legacy getters (deprecated - use currentState)
  DrawingInteraction get interactionMode => _interactionMode;

  /// Origem da importação pendente.
  /// Não-null APENAS quando estamos em [DrawingState.reviewing] vindo de import.
  /// Usado pelo formulário para pré-preencher nome e preservar origem correta.
  DrawingOrigin? get pendingImportOrigin =>
      _stateMachine.currentState == DrawingState.reviewing
      ? _importOrchestrator.pendingImportOrigin
      : null;

  // New state machine getters
  DrawingState get currentState => _stateMachine.currentState;
  DrawingTool get currentTool => _stateMachine.currentTool;

  /// Ferramenta Teste armada neste sketch. Não herda para o próximo desenho.
  bool get isSketchingTest => _sketchAsTest;

  /// Tipo a persistir. Teste só com sketch de teste em drawing ou reviewing.
  DrawingType get pendingDrawingType {
    final state = _stateMachine.currentState;
    final liveSketch =
        state == DrawingState.drawing || state == DrawingState.reviewing;
    if (_sketchAsTest && liveSketch) return DrawingType.teste;
    return DrawingType.talhao;
  }

  BooleanOperationType get booleanOperation => _stateMachine.booleanOperation;

  /// Recorte interno do talhão selecionado (moita), sem abrir revisão.
  bool get isCuttingHole => _holeCutFeatureId != null;

  String? get holeCutFeatureId => _holeCutFeatureId;

  bool get canStartHoleCutFromSketch {
    if (isCuttingHole) return false;
    if (currentState != DrawingState.drawing) return false;
    if (currentTool != DrawingTool.polygon) return false;
    if (!canFinishDrawing) return false;
    final geom = buildSketchLiveGeometry();
    if (geom is! DrawingPolygon) return false;
    if (geom.coordinates.isEmpty) return false;
    return geom.coordinates.first.length >= 4;
  }

  /// Bloqueia taps contextuais do mapa (talhões, pins, sheets) enquanto o
  /// usuário está desenhando, revisando, editando ou em fluxos exclusivos.
  ///
  /// [DrawingState.selected] permanece false — seleção de feature existente
  /// continua abrindo o sheet de desenho.
  bool get suppressesMapContextTaps {
    switch (currentState) {
      case DrawingState.armed:
      case DrawingState.drawing:
      case DrawingState.reviewing:
      case DrawingState.editing:
      case DrawingState.importPreview:
      case DrawingState.booleanOperation:
      case DrawingState.gpsTracking:
        return true;
      case DrawingState.idle:
      case DrawingState.selected:
        return false;
    }
  }

  DrawingFeature? get pendingFeatureA =>
      _booleanOpsOrchestrator.pendingFeatureA;
  DrawingFeature? get pendingFeatureB =>
      _booleanOpsOrchestrator.pendingFeatureB;
  DrawingGeometry? get previewGeometry => _previewGeometry;
  String? get intersectionWarningMessage => _intersectionWarningMessage;
  bool get hasPendingImportWarning =>
      _stateMachine.currentState == DrawingState.importPreview &&
      _isImportedOrigin(_importOrchestrator.pendingImportOrigin) &&
      _isImportedWarningMessage(_validationResult.message);
  String? get pendingImportWarningMessage => hasPendingImportWarning
      ? _importWarningMessageFor(_validationResult.message)
      : null;
  double get reviewAreaHa =>
      _stateMachine.currentState == DrawingState.reviewing
      ? _reviewAreaHa
      : liveAreaHa;
  double get reviewPerimeterKm =>
      _stateMachine.currentState == DrawingState.reviewing
      ? _reviewPerimeterKm
      : livePerimeterKm;

  // Retorna a geometria sendo desenhada ou o preview de importação
  DrawingGeometry? get liveGeometry {
    // GPS: o anel fica aberto em [gpsVertices].
    // DrawingPolygon fecha o anel no construtor (duplica o primeiro ponto).
    // O fechamento só acontece em finalizeGpsTracking().
    if (_stateMachine.currentState == DrawingState.gpsTracking) {
      return null;
    }

    final isEditing =
        _interactionMode == DrawingInteraction.editing ||
        _stateMachine.currentState == DrawingState.editing;
    if (isEditing) {
      return _editGeometry;
    }

    final isPreviewing =
        _interactionMode == DrawingInteraction.importPreview ||
        _stateMachine.currentState == DrawingState.importPreview ||
        _stateMachine.currentState == DrawingState.booleanOperation;
    if (isPreviewing) {
      return _previewGeometry;
    }

    if (_stateMachine.currentState == DrawingState.reviewing) {
      if (_previewGeometry != null) return _previewGeometry;
      if (_reviewGeometrySnapshot != null) return _reviewGeometrySnapshot;
    }

    final sketch = buildSketchLiveGeometry();
    if (sketch != null) return sketch;

    return _manualSketch;
  }

  DrawingFeature? get _holeCutFeature {
    final id = _holeCutFeatureId;
    if (id == null) return null;
    if (id == kSketchHoleCutFeatureId) {
      final base = _holeCutSketchBase;
      if (base == null) return null;
      final now = DateTime.now();
      return DrawingFeature(
        id: id,
        geometry: base,
        properties: DrawingProperties(
          nome: '',
          tipo: DrawingType.talhao,
          origem: DrawingOrigin.desenho_manual,
          status: DrawingStatus.rascunho,
          autorId: 'sketch',
          autorTipo: AuthorType.sistema,
          areaHa: DrawingUtils.calculateGeometryArea(base),
          versao: 1,
          ativo: true,
          createdAt: now,
          updatedAt: now,
          syncStatus: SyncStatus.local_only,
        ),
      );
    }
    final selected = _selectedFeature;
    if (selected != null && selected.id == id) return selected;
    for (final feature in _features) {
      if (feature.id == id) return feature;
    }
    return null;
  }

  void _restorePolygonSketchFromHoleCut(DrawingGeometry geometry) {
    if (geometry is! DrawingPolygon || geometry.coordinates.isEmpty) return;
    _clearSketchState();
    final ring = geometry.coordinates.first;
    if (ring.length < 3) return;
    final closed =
        ring.length >= 4 &&
        (ring.first[0] - ring.last[0]).abs() < 1e-9 &&
        (ring.first[1] - ring.last[1]).abs() < 1e-9;
    final end = closed ? ring.length - 1 : ring.length;
    for (var i = 0; i < end; i++) {
      final pt = ring[i];
      _currentPoints.add(LatLng(pt[1], pt[0]));
    }
  }

  /// Talhão em recorte: a base, ou a base com o furo quando [DrawingUtils.tryAddHole] aceita.
  /// O sketch em [liveGeometry] continua sendo só o anel novo.
  DrawingGeometry? get holeCutPreviewGeometry {
    final feature = _holeCutFeature;
    if (feature == null) return null;
    final hole = buildSketchLiveGeometry();
    if (hole == null) return feature.geometry;
    return DrawingUtils.tryAddHole(feature.geometry, hole) ?? feature.geometry;
  }

  void appendDrawingPoint(LatLng point) {
    switch (currentTool) {
      case DrawingTool.polygon:
      case DrawingTool.rectangle:
      case DrawingTool.circle:
        appendPolygonPoint(point);
      case DrawingTool.pivot:
        handlePivotTap(point);
      case DrawingTool.freehand:
        break;
      default:
        appendPolygonPoint(point);
    }
  }

  // Manual Sketch State
  DrawingGeometry? _manualSketch;

  // Editing State
  DrawingGeometry? _editGeometry;
  String? _editGeometrySnapshotJson;
  final DrawingHistory _history = DrawingHistory();

  // ─── Getters de Undo/Redo (Sprint 2) ──────────────────────────────────
  /// `true` quando há vértices de desenho que podem ser desfeitos.
  bool get canUndo {
    if (_stateMachine.currentState == DrawingState.drawing) {
      switch (_stateMachine.currentTool) {
        case DrawingTool.freehand:
          return _freehandPoints.isNotEmpty;
        case DrawingTool.pivot:
          return _pivotCenter != null;
        case DrawingTool.polygon:
        default:
          return _currentPoints.length > 1;
      }
    }
    return _history.canUndo;
  }

  /// `true` quando há estados futuros que podem ser refeitos (só em editing).
  bool get canRedo => _history.canRedo;
  bool get hasPendingEditChanges {
    if (_editGeometry == null || _editGeometrySnapshotJson == null) {
      return false;
    }
    return _serializeGeometry(_editGeometry!) != _editGeometrySnapshotJson;
  }
  // ──────────────────────────────────────────────────────────────────────

  // Metrics Getters
  /// Retorna a área em hectares da geometria sendo desenhada.
  ///
  /// No recorte, usa o talhão com o furo (quando o anel já cabe) em vez da
  /// área isolada do buraco.
  double get liveAreaHa {
    if (isCuttingHole) {
      final preview = holeCutPreviewGeometry;
      if (preview != null) {
        return DrawingUtils.calculateGeometryArea(preview);
      }
    }
    final g = liveGeometry;
    if (g == null) return 0.0;
    // ⚡ Usar método unificado
    return DrawingUtils.calculateGeometryArea(g);
  }

  double get livePerimeterKm => DrawingUtils.calculatePerimeterKm(liveGeometry);
  List<double> get liveSegmentsKm =>
      DrawingUtils.calculateSegmentsKm(liveGeometry);

  /// Azimute (0-360°) do último segmento útil da geometria em desenho.
  double? get liveAzimuthDegrees {
    List<LatLng> pts = [];
    if (_stateMachine.currentState == DrawingState.gpsTracking &&
        _gpsOrchestrator.gpsVertices.length >= 2) {
      pts = _gpsOrchestrator.gpsVertices;
    } else if (_currentPoints.length >= 2) {
      pts = _currentPoints;
    } else {
      final geom = liveGeometry;
      if (geom is DrawingPolygon &&
          geom.coordinates.isNotEmpty &&
          geom.coordinates.first.length >= 2) {
        pts = geom.coordinates.first
            .take(geom.coordinates.first.length - 1)
            .map((p) => LatLng(p[1], p[0]))
            .toList();
      }
    }
    if (pts.length < 2) return null;
    final a = pts[pts.length - 2];
    final b = pts[pts.length - 1];
    return DrawingUtils.bearingDegrees(a, b);
  }

  // ===========================================================================
  // INTERACTION FLOW
  // ===========================================================================

  /// Returns the text instruction for the tooltip
  String get instructionText {
    if (isCuttingHole &&
        _interactionMode == DrawingInteraction.normal &&
        (_stateMachine.currentState == DrawingState.armed ||
            _stateMachine.currentState == DrawingState.drawing)) {
      return 'Desenhe o contorno da parte que sai da área';
    }
    if (_stateMachine.currentState == DrawingState.drawing &&
        _intersectionWarningMessage != null) {
      return _intersectionWarningMessage!;
    }
    if (_errorMessage != null) return "Erro: $_errorMessage";
    if (!_validationResult.isValid) {
      return "⚠️ ${_validationResult.message}"; // Validation Error
    }

    switch (_interactionMode) {
      case DrawingInteraction.importing:
        return "Selecione o formato do arquivo (KML/KMZ)";
      case DrawingInteraction.importPreview:
        return "Confira a área e confirme ou cancele";
      case DrawingInteraction.unionSelection:
        if (pendingFeatureB == null) {
          return "Seleção de União: Toque na segunda área";
        }
        return "Confirme a união das áreas";
      case DrawingInteraction.differenceSelection:
        if (_previewGeometry == null) {
          return "Seleção de Diferença: Toque na área a subtrair";
        }
        return "Confirme a subtração";
      case DrawingInteraction.intersectionSelection:
        if (pendingFeatureB == null) {
          return "Seleção de Interseção: Toque na segunda área";
        }
        return "Confirme a interseção";

      case DrawingInteraction.editing:
        if (_isHighComplexity) {
          return "⚠️ Área complexa — validação simplificada";
        }
        if (_isSnapping) return "⚡ Ponto ajustado (snap)";
        return "Arraste: Mover • Toque na linha: Adicionar • Toque no ponto: Remover";
      case DrawingInteraction.normal:
        // 🔧 FIX-DRAW-FLOW-01: Consultar state machine para armed/drawing
        if (_stateMachine.currentState == DrawingState.armed) {
          return _instructionForActiveTool();
        }
        if (_stateMachine.currentState == DrawingState.drawing ||
            _currentPoints.isNotEmpty ||
            _freehandPoints.isNotEmpty ||
            _pivotCenter != null) {
          return _instructionForActiveTool();
        }
        // Manual Drawing Logic (legacy _manualSketch)
        if (_manualSketch == null) {
          // Idle / Ready to start
          return "Selecione uma ferramenta ou toque no mapa";
        } else {
          // Sketch in progress
          int pointCount = 0;
          if (_manualSketch is DrawingPolygon) {
            final poly = _manualSketch as DrawingPolygon;
            if (poly.coordinates.isNotEmpty) {
              pointCount = poly.coordinates.first.length;
            }
          }

          if (pointCount == 0) {
            return "Toque no mapa para iniciar o desenho";
          }
          if (_isSnapping) return "⚡ Ponto ajustado (snap)";
          if (pointCount < 3) {
            return "Continue tocando para desenhar a área";
          }
          return "Toque para continuar ou no ponto inicial para fechar";
        }
    }
  }

  bool get isDirty => _isDirty;

  // Error State
  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _duplicateContourNotice;
  List<String> _importSkippedDuplicateLabels = const [];

  /// Mensagem única após redirecionar para talhão já existente (consumir na UI).
  String? takeDuplicateContourNotice() {
    final message = _duplicateContourNotice;
    _duplicateContourNotice = null;
    return message;
  }

  /// Rótulos dos polígonos ignorados num import KML multi (consumir na UI).
  List<String> takeImportSkippedDuplicateLabels() {
    final labels = List<String>.from(_importSkippedDuplicateLabels);
    _importSkippedDuplicateLabels = const [];
    return labels;
  }

  void clearError() {
    // ⚡ OTIMIZAÇÃO: Só notificar se algo realmente mudou
    if (_errorMessage == null && _validationResult.isValid) {
      return; // Nada mudou, evitar rebuild
    }

    _errorMessage = null;
    _validationResult = const DrawingValidationResult.valid();
    notifyListeners();
  }

  // Validation State
  DrawingValidationResult _validationResult =
      const DrawingValidationResult.valid();
  DrawingValidationResult get validationResult => _validationResult;

  bool _hasSelfIntersection = false;
  bool get hasSelfIntersection => _hasSelfIntersection;
  String? _intersectionWarningMessage;

  Set<int> _intersectingSegmentIndices = {};
  Set<int> get intersectingSegmentIndices => _intersectingSegmentIndices;

  void _updateRealTimeIntersection() {
    DrawingGeometry? geom = liveGeometry;
    if (geom is DrawingPolygon) {
      final sketch =
          (_stateMachine.currentState == DrawingState.drawing ||
              _stateMachine.currentState == DrawingState.armed) &&
          _stateMachine.currentTool == DrawingTool.polygon;
      _intersectingSegmentIndices = DrawingUtils.findSelfIntersectingSegments(
        geom,
        ignoreClosingEdge: sketch,
      );
      _hasSelfIntersection = _intersectingSegmentIndices.isNotEmpty;
      if (sketch) _intersectionWarningMessage = null;
    } else {
      _intersectingSegmentIndices = {};
      _hasSelfIntersection = false;
    }
  }

  /// Anel fechado, incluindo a aresta de volta ao início. Só na hora de terminar.
  bool _closedRingCrosses() {
    if (_stateMachine.currentTool != DrawingTool.polygon) return false;
    final geom = liveGeometry;
    if (geom is! DrawingPolygon) return false;
    return DrawingUtils.findSelfIntersectingSegments(geom).isNotEmpty;
  }

  void _captureReviewMetrics(DrawingGeometry? geometry) {
    if (geometry == null) {
      _reviewAreaHa = 0.0;
      _reviewPerimeterKm = 0.0;
      return;
    }
    _reviewAreaHa = DrawingUtils.calculateGeometryArea(geometry);
    _reviewPerimeterKm = DrawingUtils.calculatePerimeterKm(geometry);
  }

  bool _isSelfIntersectionMessage(String? message) {
    final text = (message ?? '').toLowerCase();
    return text.contains('auto-interse') ||
        (text.contains('linhas') && text.contains('cruz'));
  }

  bool _isOverlapMessage(String? message) =>
      (message ?? '').toLowerCase().contains('sobreposição');

  bool _isImportedOrigin(DrawingOrigin? origin) =>
      origin == DrawingOrigin.importacao_kml ||
      origin == DrawingOrigin.importacao_kmz;

  bool _isImportedWarningMessage(String? message) =>
      _isSelfIntersectionMessage(message) || _isOverlapMessage(message);

  String _importWarningMessageFor(String? message) {
    if (_isSelfIntersectionMessage(message)) {
      return 'Linhas da geometria importada se cruzam. O arquivo será salvo e poderá ser ajustado depois.';
    }
    if (_isOverlapMessage(message)) {
      return 'A geometria importada sobrepõe uma área existente. O arquivo será salvo e poderá ser ajustado depois.';
    }
    return message ?? 'A geometria importada possui ajustes pendentes.';
  }

  void validateGeometry(DrawingGeometry? g, {bool forceFull = false}) {
    if (g == null) {
      _validationResult = const DrawingValidationResult.valid();
      return;
    }

    // Complexity Check
    final count = DrawingUtils.getVertexCount(g);
    _isHighComplexity = count > _complexityThreshold;

    // Use simplified validation for high complexity unless forced (e.g. on save)
    final skipExpensive = _isHighComplexity && !forceFull;
    final skipOverlapChecks =
        isSketchingTest ||
        _selectedFeature?.properties.tipo == DrawingType.teste;

    final stopwatch = Stopwatch()..start();

    _validationResult = DrawingUtils.validateTopology(
      g,
      existingFeatures: _features,
      ignoreId: _selectedFeature?.id,
      skipExpensiveChecks: skipExpensive,
      skipOverlapChecks: skipOverlapChecks,
    );

    stopwatch.stop();
    if (stopwatch.elapsedMilliseconds > 16) {
      if (kDebugMode) {
        AppLogger.debug(
          'Validation took ${stopwatch.elapsedMilliseconds}ms (Vertices: $count)',
          tag: 'DrawingController',
        );
      }
    }
  }

  /// Returns the number of selectable polygon parts in [geometry].
  int polygonPartCount(DrawingGeometry? geometry) {
    if (geometry == null) return 0;
    if (geometry is DrawingPolygon) {
      return geometry.coordinates.isNotEmpty ? 1 : 0;
    }
    if (geometry is DrawingMultiPolygon) {
      return geometry.coordinates.where((poly) => poly.isNotEmpty).length;
    }
    return 0;
  }

  /// Adiciona uma nova feature ao mapa após validação.
  ///
  /// Delega construção para [DrawingFeatureCrudService.buildFeature].
  /// Valida topologia antes de persistir.
  Future<DrawingFeature?> addFeature({
    required DrawingGeometry geometry,
    required String nome,
    required DrawingType tipo,
    required DrawingOrigin origem,
    required String autorId,
    required AuthorType autorTipo,
    String? subtipo,
    double? raioMetros,
    String? clienteId,
    String? fazendaId,
    String? grupo,
    int? cor,
  }) async {
    geometry = DrawingUtils.normalizeGeometry(geometry);
    _importSkippedDuplicateLabels = const [];

    final existingBeforeValidation = findActiveFeatureWithSameGeometry(
      candidates: _features,
      tipo: tipo,
      clienteId: clienteId,
      geometry: geometry,
    );
    if (existingBeforeValidation != null) {
      _focusExistingContour(existingBeforeValidation);
      return existingBeforeValidation;
    }

    validateGeometry(geometry);
    if (!_validationResult.isValid) {
      if (_isImportedOrigin(origem) &&
          _isImportedWarningMessage(_validationResult.message)) {
        _intersectionWarningMessage = _importWarningMessageFor(
          _validationResult.message,
        );
        _errorMessage = null;
      } else if (_isSelfIntersectionMessage(_validationResult.message)) {
        _intersectionWarningMessage =
            'Linhas se cruzam. Salve e edite os vértices depois.';
      } else {
        _errorMessage = _validationResult.message;
        notifyListeners();
        return null;
      }
    }

    final newFeature = await _crudService.saveFeature(
      geometry: geometry,
      nome: nome,
      tipo: tipo,
      origem: origem,
      autorId: autorId,
      autorTipo: autorTipo,
      persistFeature: _repository.saveFeature,
      getTotalAreaByClienteId: _repository.getTotalAreaByClienteId,
      onClientAreaUpdate: _onClientAreaUpdate,
      subtipo: subtipo,
      raioMetros: raioMetros,
      clienteId: clienteId,
      fazendaId: fazendaId,
      grupo: grupo,
      cor: cor,
    );

    _features.add(newFeature);
    _completeNewGeometrySaveUi(newFeature);
    return newFeature;
  }

  void _completeNewGeometrySaveUi(DrawingFeature feature) {
    _selectedFeature = feature;
    _isDirty = true;
    _stateMachine.confirm();
    _importOrchestrator.clearPendingImportOrigin();
    _intersectionWarningMessage = null;
    _reviewAreaHa = 0.0;
    _reviewPerimeterKm = 0.0;
    _reviewGeometrySnapshot = null;
    _clearSketchState();
    _manualSketch = null;
    _previewGeometry = null;
    _interactionMode = DrawingInteraction.normal;
    notifyListeners();
  }

  void _focusExistingContour(DrawingFeature existing) {
    _duplicateContourNotice = 'Esse contorno já está no mapa.';
    _completeNewGeometrySaveUi(existing);
  }

  /// Adiciona uma ou várias features a partir de uma geometria composta.
  ///
  /// MultiPolygon com N partes vira N talhões individuais com nomes sequenciais.
  /// Atualiza a área do cliente apenas uma vez ao final.
  Future<List<DrawingFeature>> addFeaturesFromGeometry({
    required DrawingGeometry geometry,
    required String nome,
    required DrawingType tipo,
    required DrawingOrigin origem,
    required String autorId,
    required AuthorType autorTipo,
    String? subtipo,
    double? raioMetros,
    String? clienteId,
    String? fazendaId,
    String? grupo,
    int? cor,
  }) async {
    geometry = DrawingUtils.normalizeGeometry(geometry);
    final parts = DrawingUtils.explodeToPolygons(geometry);
    if (parts.isEmpty) return const [];

    if (parts.length == 1) {
      final single = await addFeature(
        geometry: parts.first,
        nome: nome,
        tipo: tipo,
        origem: origem,
        autorId: autorId,
        autorTipo: autorTipo,
        subtipo: subtipo,
        raioMetros: raioMetros,
        clienteId: clienteId,
        fazendaId: fazendaId,
        grupo: grupo,
        cor: cor,
      );
      return single != null ? [single] : const [];
    }

    validateGeometry(geometry);
    if (!_validationResult.isValid) {
      if (_isImportedOrigin(origem) &&
          _isImportedWarningMessage(_validationResult.message)) {
        _intersectionWarningMessage = _importWarningMessageFor(
          _validationResult.message,
        );
        _errorMessage = null;
      } else if (_isSelfIntersectionMessage(_validationResult.message)) {
        _intersectionWarningMessage =
            'Linhas se cruzam. Salve e edite os vértices depois.';
      } else {
        _errorMessage = _validationResult.message;
        notifyListeners();
        return const [];
      }
    }

    final names = DrawingUtils.buildSequentialFieldNames(nome, parts.length);
    final created = <DrawingFeature>[];
    final skippedLabels = <String>[];
    _importSkippedDuplicateLabels = const [];

    for (var i = 0; i < parts.length; i++) {
      final partGeometry = DrawingUtils.normalizeGeometry(parts[i]);
      final existingContour = findActiveFeatureWithSameGeometry(
        candidates: _features,
        tipo: tipo,
        clienteId: clienteId,
        geometry: partGeometry,
      );
      if (existingContour != null) {
        skippedLabels.add(names[i]);
        continue;
      }

      final newFeature = await _crudService.saveFeature(
        geometry: partGeometry,
        nome: names[i],
        tipo: tipo,
        origem: origem,
        autorId: autorId,
        autorTipo: autorTipo,
        persistFeature: _repository.saveFeature,
        subtipo: subtipo,
        raioMetros: raioMetros,
        clienteId: clienteId,
        fazendaId: fazendaId,
        grupo: grupo,
        cor: cor,
      );
      _features.add(newFeature);
      created.add(newFeature);
    }

    if (skippedLabels.isNotEmpty) {
      _importSkippedDuplicateLabels = skippedLabels;
    }

    if (created.isEmpty) {
      if (skippedLabels.isNotEmpty) {
        final anchor = findActiveFeatureWithSameGeometry(
          candidates: _features,
          tipo: tipo,
          clienteId: clienteId,
          geometry: DrawingUtils.normalizeGeometry(parts.first),
        );
        if (anchor != null) {
          _focusExistingContour(anchor);
        } else {
          notifyListeners();
        }
      }
      return const [];
    }

    if (clienteId != null && clienteId.isNotEmpty) {
      final total = await _repository.getTotalAreaByClienteId(clienteId);
      await _onClientAreaUpdate(clienteId, total);
    }

    _completeNewGeometrySaveUi(created.first);
    return created;
  }

  /// Divide a feature selecionada quando ela contém um MultiPolygon composto.
  Future<void> splitSelectedFeature() async {
    final feature = _selectedFeature;
    if (feature == null) return;

    final polygons = DrawingUtils.explodeToPolygons(feature.geometry);
    if (polygons.length <= 1) return;

    final names = DrawingUtils.buildSequentialFieldNames(
      feature.properties.nome,
      polygons.length,
    );
    final originalId = feature.id;
    final clienteId = feature.properties.clienteId;
    final created = <DrawingFeature>[];

    for (var i = 0; i < polygons.length; i++) {
      final newFeature = await _crudService.saveFeature(
        geometry: DrawingUtils.normalizeGeometry(polygons[i]),
        nome: names[i],
        tipo: feature.properties.tipo,
        origem: feature.properties.origem,
        autorId: feature.properties.autorId,
        autorTipo: feature.properties.autorTipo,
        persistFeature: _repository.saveFeature,
        subtipo: feature.properties.subtipo,
        raioMetros: feature.properties.raioMetros,
        clienteId: clienteId,
        fazendaId: feature.properties.fazendaId,
        grupo: feature.properties.grupo,
        cor: feature.properties.cor,
      );
      _features.add(newFeature);
      created.add(newFeature);
    }

    deleteFeature(originalId);

    _selectedFeature = created.first;
    _selectedFeatureIds.clear();
    _isDirty = true;
    notifyListeners();
  }

  /// Updates an existing feature (Attributes or Geometry).
  /// Delega para [DrawingFeatureCrudService.buildUpdate].
  /// TRIGGERS VERSIONING if geometry changed.
  ///
  /// A troca de geometria espera a versão anterior ficar inativa antes de
  /// gravar a nova, e uma fila impede duas versões ao mesmo tempo.
  Future<void> updateFeature(
    String id, {
    String? nome,
    DrawingStatus? status,
    DrawingGeometry? newGeometry,
    String? editorId,
    AuthorType? editorType,
    double? raioMetros,
  }) {
    final result = Completer<void>();
    void job() {
      final future = _applyFeatureUpdate(
        id,
        nome: nome,
        status: status,
        newGeometry: newGeometry,
        editorId: editorId,
        editorType: editorType,
        raioMetros: raioMetros,
      );
      future
          .then((_) {
            if (!result.isCompleted) result.complete();
          })
          .catchError((Object error, StackTrace stackTrace) {
            if (!result.isCompleted) result.completeError(error, stackTrace);
          })
          .whenComplete(_finishGeometryWrite);
    }

    if (_geometryWriteBusy) {
      _geometryWriteQueue.add(job);
    } else {
      _geometryWriteBusy = true;
      job();
    }
    return result.future;
  }

  void _finishGeometryWrite() {
    if (_geometryWriteQueue.isNotEmpty) {
      final next = _geometryWriteQueue.removeAt(0);
      _geometryWriteBusy = true;
      next();
      return;
    }
    _geometryWriteBusy = false;
    final idle = _geometryWriteIdle;
    _geometryWriteIdle = null;
    if (idle != null && !idle.isCompleted) idle.complete();
  }

  Future<void> _applyFeatureUpdate(
    String id, {
    String? nome,
    DrawingStatus? status,
    DrawingGeometry? newGeometry,
    String? editorId,
    AuthorType? editorType,
    double? raioMetros,
  }) async {
    final index = _features.indexWhere((f) => f.id == id);
    if (index == -1 || _isDisposed) return;

    final oldFeature = _features[index];
    if (oldFeature.isLinkedMirror) {
      final geometry = newGeometry ?? oldFeature.geometry;
      final updated = DrawingFeature(
        id: oldFeature.id,
        geometry: geometry,
        properties: oldFeature.properties.copyWith(
          nome: nome,
          status: status,
          areaHa: newGeometry == null
              ? oldFeature.properties.areaHa
              : DrawingUtils.calculateGeometryArea(geometry),
          updatedAt: DateTime.now(),
          syncStatus: SyncStatus.synced,
        ),
      );
      _features[index] = updated;
      if (_selectedFeature?.id == id) {
        _selectedFeature = updated;
      }
      _isDirty = true;
      if (!_isDisposed) notifyListeners();
      await _repository.saveFeature(updated);
      return;
    }
    final (:updated, :deactivated) = _crudService.buildUpdate(
      oldFeature,
      nome: nome,
      status: status,
      newGeometry: newGeometry,
      editorId: editorId,
      editorType: editorType,
      raioMetros: raioMetros,
    );

    _features[index] = updated;
    if (_selectedFeature?.id == id) {
      _selectedFeature = updated;
    }
    _isDirty = true;
    if (!_isDisposed) notifyListeners();

    if (deactivated != null) {
      await _repository.saveFeature(deactivated);
    }
    await _repository.saveFeature(updated);
  }

  _VersionCollapse _collapseActiveVersions(List<DrawingFeature> active) {
    final byId = {for (final feature in active) feature.id: feature};
    final superseded = <String>{};
    for (final feature in active) {
      var previous = feature.properties.versaoAnteriorId;
      final seen = <String>{};
      while (previous != null && previous.isNotEmpty && seen.add(previous)) {
        if (byId.containsKey(previous)) superseded.add(previous);
        previous = byId[previous]?.properties.versaoAnteriorId;
      }
    }

    final kept = <DrawingFeature>[];
    final stale = <DrawingFeature>[];
    for (final feature in active) {
      if (!superseded.contains(feature.id)) {
        kept.add(feature);
        continue;
      }
      stale.add(_crudService.deactivateSuperseded(feature));
    }

    // Camada 3: não tombstonar só por geometria/nome igual — legado fica ativo
    // até o usuário apagar. Pilhas duplicadas disparam aviso via
    // [buildDuplicateStackNotice] no fim de [loadFeatures].
    return _VersionCollapse(kept: kept, stale: stale);
  }

  void _retargetSelectionAfterCollapse(List<DrawingFeature> loaded) {
    final selectedId = _selectedFeature?.id;
    if (selectedId == null) return;
    if (_features.any((feature) => feature.id == selectedId)) return;

    final byId = {for (final feature in loaded) feature.id: feature};
    for (final feature in _features) {
      if (_versionChainContains(feature, selectedId, byId)) {
        _selectedFeature = feature;
        return;
      }
    }

    final replacement = resolveVisibleDrawingId(
      fieldId: selectedId,
      activeFeatures: _features,
      storedById: byId[selectedId],
    );
    if (replacement != null) {
      _selectedFeature = _features.firstWhere(
        (feature) => feature.id == replacement,
      );
      return;
    }
    _selectedFeature = null;
  }

  bool _versionChainContains(
    DrawingFeature feature,
    String ancestorId,
    Map<String, DrawingFeature> byId,
  ) {
    var previous = feature.properties.versaoAnteriorId;
    final seen = <String>{};
    while (previous != null && previous.isNotEmpty && seen.add(previous)) {
      if (previous == ancestorId) return true;
      previous = byId[previous]?.properties.versaoAnteriorId;
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // SPRINT 6: Atualiza campos agronômicos sem criar nova versão de geometria.
  // ---------------------------------------------------------------------------

  /// Atualiza campos descritivos (nome, cultura, safra, amostragem, nutrientes,
  /// clienteId, fazendaId) sem tocar na geometria — não gera nova versão no
  /// histórico de vértices.
  void updateMetadata(
    String id, {
    String? nome,
    String? cultura,
    String? material,
    String? safra,
    String? soilSamplingScheme,
    Map<String, double>? recByNutrient,
    String? clienteId,
    String? fazendaId,
  }) {
    final index = _features.indexWhere((f) => f.id == id);
    if (index == -1) return;

    final old = _features[index];
    final updated = DrawingFeature(
      id: old.id,
      geometry: old.geometry,
      properties: old.properties.copyWith(
        nome: nome,
        cultura: cultura,
        material: material,
        safra: safra,
        soilSamplingScheme: soilSamplingScheme,
        recByNutrient: recByNutrient,
        clienteId: clienteId,
        fazendaId: fazendaId,
        updatedAt: DateTime.now(),
        // Já enviado vira pendente: `local_only` seria apagado de vez.
        syncStatus: old.isLinkedMirror
            ? SyncStatus.synced
            : old.properties.syncStatus == SyncStatus.synced
            ? SyncStatus.pending_sync
            : old.properties.syncStatus,
      ),
    );

    _features[index] = updated;
    _selectedFeature = updated;
    _repository.saveFeature(updated);
    _isDirty = true;
    notifyListeners();
  }

  final Map<String, Future<void>> _adoptingLinkedMirrors = {};

  /// Clientes dos quais quem recebeu já saiu. O mapa não recria a cópia
  /// enquanto o provider ainda mostra a lista anterior.
  final Set<String> _leftLinkedClientIds = {};

  /// Tira da memória e do aparelho as cópias `vinc_` deste cliente.
  void dropLinkedMirrorsForClient(String clientId) {
    final id = clientId.trim();
    if (id.isEmpty || _isDisposed) return;
    _leftLinkedClientIds.add(id);
    var removed = false;
    _features.removeWhere((feature) {
      final match =
          feature.isLinkedMirror && (feature.properties.clienteId ?? '') == id;
      if (match) removed = true;
      return match;
    });
    final selected = _selectedFeature;
    if (selected != null &&
        selected.isLinkedMirror &&
        (selected.properties.clienteId ?? '') == id) {
      _selectedFeature = null;
      removed = true;
    }
    if (removed) {
      _isDirty = true;
      notifyListeners();
    }
    unawaited(_repository.deleteLinkedMirrorsForClient(id));
  }

  /// Um vínculo que voltou na lista pode ganhar cópia de novo.
  void syncActiveLinkedClients(Set<String> activeClientIds) {
    _leftLinkedClientIds.removeWhere(activeClientIds.contains);
  }

  /// Copia local do talhão compartilhado. Edição e exclusão ficam nesta linha.
  ///
  /// Se a cópia já existe no aparelho, ela entra como está — o contorno
  /// remoto não substitui uma edição local.
  Future<void> adoptLinkedMirrors(List<DrawingFeature> incoming) async {
    if (_isDisposed || incoming.isEmpty) return;
    final ownerIds = {for (final item in _features) item.id};
    final materialized = await _repository
        .loadMaterializedSharedSourceClientIds();
    if (_isDisposed) return;
    final pending = <Future<void>>[];
    for (final feature in incoming) {
      if (!feature.isLinkedMirror) continue;
      final clientId = feature.properties.clienteId ?? '';
      if (clientId.isNotEmpty && _leftLinkedClientIds.contains(clientId)) {
        continue;
      }
      if (!shouldKeepLinkedMirrorOnMap(
        mirrorId: feature.id,
        ownerIds: ownerIds,
        clienteId: feature.properties.clienteId,
        materializedSourceClientIds: materialized,
      )) {
        continue;
      }
      pending.add(
        _adoptingLinkedMirrors.putIfAbsent(
          feature.id,
          () => _adoptLinkedMirror(feature),
        ),
      );
    }
    await Future.wait(pending);
  }

  Future<void> _adoptLinkedMirror(DrawingFeature feature) async {
    final linkedClientId = feature.properties.clienteId ?? '';
    try {
      final stored = await _repository.getFeatureById(feature.id);
      if (_isDisposed) return;
      if (linkedClientId.isNotEmpty &&
          _leftLinkedClientIds.contains(linkedClientId)) {
        return;
      }
      final ownerIds = {for (final item in _features) item.id};
      final materialized = await _repository
          .loadMaterializedSharedSourceClientIds();
      if (_isDisposed) return;
      if (!shouldKeepLinkedMirrorOnMap(
        mirrorId: feature.id,
        ownerIds: ownerIds,
        clienteId: feature.properties.clienteId,
        materializedSourceClientIds: materialized,
      )) {
        return;
      }
      final adopted = stored ?? feature;
      _features.add(adopted);
      _isDirty = true;
      notifyListeners();
      if (stored == null) {
        if (linkedClientId.isNotEmpty &&
            _leftLinkedClientIds.contains(linkedClientId)) {
          return;
        }
        await _repository.saveFeature(feature);
      }
    } finally {
      _adoptingLinkedMirrors.remove(feature.id);
    }
  }

  /// O contorno do consultor some da camada de vínculo quando a cópia existe,
  /// inclusive depois da exclusão local.
  bool linkedMirrorCovers(String sourceId) {
    final raw = sourceId.trim();
    if (raw.isEmpty) return false;
    final mirrorId = raw.startsWith('vinc_') ? raw : 'vinc_$raw';
    return _features.any(
      (feature) => feature.id == mirrorId || feature.id == raw,
    );
  }

  void selectFeature(
    DrawingFeature? feature, {
    DrawingFeatureActionsMode actionsMode = DrawingFeatureActionsMode.compact,
  }) {
    if (_multiSelectEnabled) {
      toggleFeatureSelection(feature);
      return;
    }
    // ⚡ OTIMIZAÇÃO: Só notificar se a seleção mudou
    if (_selectedFeature?.id == feature?.id) {
      if (feature != null && _featureActionsMode != actionsMode) {
        _featureActionsMode = actionsMode;
        notifyListeners();
      }
      return; // Já está selecionado
    }

    if (feature == null) {
      _selectedFeature = null;
      _featureActionsMode = DrawingFeatureActionsMode.compact;
      // Se SM estiver em selected, voltar ao idle
      if (_stateMachine.currentState == DrawingState.selected) {
        _stateMachine.exitSelected();
      }
    } else {
      _featureActionsMode = actionsMode;
      _selectedFeature = _features.firstWhere(
        (f) => f.id == feature.id,
        orElse: () =>
            feature, // Use the provided feature instance if not found in list
      );
      // Transicionar para selected se estiver em idle
      if (_stateMachine.currentState == DrawingState.idle) {
        _stateMachine.startSelected();
      }
    }
    notifyListeners();
  }

  void setMultiSelectEnabled(bool enabled) {
    if (_multiSelectEnabled == enabled) return;
    _multiSelectEnabled = enabled;
    if (!enabled) {
      _selectedFeatureIds.clear();
    } else if (_selectedFeature != null) {
      _selectedFeatureIds.add(_selectedFeature!.id);
    }
    notifyListeners();
  }

  void toggleFeatureSelection(DrawingFeature? feature) {
    if (!_multiSelectEnabled || feature == null) return;
    if (_selectedFeatureIds.contains(feature.id)) {
      _selectedFeatureIds.remove(feature.id);
    } else {
      _selectedFeatureIds.add(feature.id);
    }
    _selectedFeature = _selectedFeatureIds.isEmpty
        ? null
        : features.firstWhere(
            (f) => _selectedFeatureIds.contains(f.id),
            orElse: () => feature,
          );
    notifyListeners();
  }

  void clearMultiSelection() {
    if (_selectedFeatureIds.isEmpty) return;
    _selectedFeatureIds.clear();
    _selectedFeature = null;
    notifyListeners();
  }

  void selectByGroup(String group) {
    final ids = features
        .where((f) => (f.properties.grupo ?? '').trim() == group.trim())
        .map((f) => f.id)
        .toSet();
    _selectedFeatureIds
      ..clear()
      ..addAll(ids);
    _selectedFeature = ids.isEmpty
        ? null
        : features.firstWhere((f) => ids.contains(f.id));
    notifyListeners();
  }

  Future<void> duplicateSelectedFeatures() async {
    final source = selectedFeatures;
    if (source.isEmpty) return;
    final created = <DrawingFeature>[];
    for (final feature in source) {
      final shifted = _translateGeometry(
        feature.geometry,
        deltaLat: 0.00018,
        deltaLng: 0.00018,
      );
      final clone = await _crudService.saveFeature(
        geometry: shifted,
        nome: '${feature.properties.nome} (cópia)',
        tipo: feature.properties.tipo,
        origem: DrawingOrigin.gerado_sistema,
        autorId: feature.properties.autorId,
        autorTipo: feature.properties.autorTipo,
        persistFeature: _repository.saveFeature,
        getTotalAreaByClienteId: _repository.getTotalAreaByClienteId,
        onClientAreaUpdate: _onClientAreaUpdate,
        subtipo: feature.properties.subtipo,
        raioMetros: feature.properties.raioMetros,
        clienteId: feature.properties.clienteId,
        fazendaId: feature.properties.fazendaId,
        grupo: feature.properties.grupo,
        cor: feature.properties.cor,
      );
      _features.add(clone);
      created.add(clone);
    }
    _selectedFeatureIds
      ..clear()
      ..addAll(created.map((e) => e.id));
    _selectedFeature = created.isNotEmpty ? created.first : null;
    _isDirty = true;
    notifyListeners();
  }

  Future<void> moveSelectedFeatures({
    required double deltaLat,
    required double deltaLng,
  }) async {
    if (_selectedFeatureIds.isEmpty) return;
    final canMoveAll = selectedFeatures.every(
      (feature) => _isGeometryWithinWorldBounds(
        _translateGeometry(
          feature.geometry,
          deltaLat: deltaLat,
          deltaLng: deltaLng,
        ),
      ),
    );
    if (!canMoveAll) {
      _errorMessage =
          'Movimento inválido: uma ou mais coordenadas sairiam dos limites do mapa.';
      notifyListeners();
      return;
    }
    final updatedIds = <String>{};
    final affectedClientIds = <String>{};
    for (int i = 0; i < _features.length; i++) {
      final feature = _features[i];
      if (!_selectedFeatureIds.contains(feature.id)) continue;
      final movedGeometry = _translateGeometry(
        feature.geometry,
        deltaLat: deltaLat,
        deltaLng: deltaLng,
      );
      final (:updated, :deactivated) = _crudService.buildUpdate(
        feature,
        newGeometry: movedGeometry,
        editorId: feature.properties.autorId,
        editorType: feature.properties.autorTipo,
      );
      if (deactivated != null) await _repository.saveFeature(deactivated);
      _features[i] = updated;
      updatedIds.add(updated.id);
      await _repository.saveFeature(updated);
      final clientId = feature.properties.clienteId;
      if (clientId != null && clientId.isNotEmpty) {
        affectedClientIds.add(clientId);
      }
    }
    _selectedFeatureIds
      ..clear()
      ..addAll(updatedIds);
    await _refreshClientAreas(affectedClientIds);
    _selectedFeature = updatedIds.isEmpty
        ? null
        : _features.firstWhere((f) => updatedIds.contains(f.id));
    _isDirty = true;
    notifyListeners();
  }

  Future<void> _refreshClientAreas(Iterable<String> clientIds) async {
    for (final clientId in clientIds) {
      final total = await _repository.getTotalAreaByClienteId(clientId);
      await _onClientAreaUpdate(clientId, total);
    }
  }

  bool _isGeometryWithinWorldBounds(DrawingGeometry geometry) {
    Iterable<List<double>> coordinates;
    if (geometry is DrawingPolygon) {
      coordinates = geometry.coordinates.expand((ring) => ring);
    } else if (geometry is DrawingMultiPolygon) {
      coordinates = geometry.coordinates
          .expand((polygon) => polygon)
          .expand((ring) => ring);
    } else {
      return true;
    }
    return coordinates.every(
      (point) =>
          point.length >= 2 &&
          point[0] >= -180 &&
          point[0] <= 180 &&
          point[1] >= -90 &&
          point[1] <= 90,
    );
  }

  void deleteSelectedFeatures() {
    final ids = _selectedFeatureIds.toList(growable: false);
    for (final id in ids) {
      deleteFeature(id);
    }
    _selectedFeatureIds.clear();
    _selectedFeature = null;
    notifyListeners();
  }

  DrawingGeometry _translateGeometry(
    DrawingGeometry geometry, {
    required double deltaLat,
    required double deltaLng,
  }) {
    if (geometry is DrawingPolygon) {
      final coords = geometry.coordinates
          .map(
            (ring) => ring
                .map((p) => <double>[p[0] + deltaLng, p[1] + deltaLat])
                .toList(),
          )
          .toList();
      return DrawingPolygon(coordinates: coords);
    }
    if (geometry is DrawingMultiPolygon) {
      final coords = geometry.coordinates
          .map(
            (poly) => poly
                .map(
                  (ring) => ring
                      .map((p) => <double>[p[0] + deltaLng, p[1] + deltaLat])
                      .toList(),
                )
                .toList(),
          )
          .toList();
      return DrawingMultiPolygon(coordinates: coords);
    }
    return geometry;
  }

  void deleteFeature(String id) {
    final index = _features.indexWhere((f) => f.id == id);
    if (index == -1) return;

    final feature = _features[index];
    final generation = (_deleteGeneration[id] ?? 0) + 1;
    _deleteGeneration[id] = generation;

    // Se já sincronizado, manter na lista como deleted_local
    // para que o sync posterior propague a exclusão ao servidor.
    if (feature.properties.syncStatus == SyncStatus.synced ||
        feature.properties.syncStatus == SyncStatus.pending_sync) {
      _features[index] = DrawingFeature(
        id: feature.id,
        geometry: feature.geometry,
        properties: feature.properties.copyWith(
          ativo: false,
          syncStatus: SyncStatus.deleted_local,
          updatedAt: DateTime.now(),
        ),
      );
    } else {
      _features.removeAt(index);
    }

    if (_selectedFeature?.id == id) {
      _selectedFeature = null;
    }
    _isDirty = true;
    notifyListeners();
    unawaited(_persistDelete(id, feature.properties.clienteId, generation));
  }

  Future<void> _persistDelete(
    String id,
    String? clienteId,
    int generation,
  ) async {
    if (_deleteGeneration[id] != generation || _isDisposed) return;
    await _repository.deleteFeature(id);
    if (_isDisposed) return;
    if (_deleteGeneration[id] != generation) {
      final index = _features.indexWhere((feature) => feature.id == id);
      if (index != -1) {
        await _repository.saveFeature(_features[index]);
      }
      return;
    }
    await _refreshClientAreaIfCurrent(id, clienteId, generation);
  }

  /// Restaura uma feature excluída (Undo action).
  ///
  /// O túmulo `deleted_local` continua na lista com o mesmo id. O desfazer
  /// substitui essa linha e invalida o delete que ainda não terminou.
  void restoreFeature(DrawingFeature feature) {
    if (_isDisposed) return;
    final generation = (_deleteGeneration[feature.id] ?? 0) + 1;
    _deleteGeneration[feature.id] = generation;
    final restored = _featureForUndo(feature);
    final index = _features.indexWhere((item) => item.id == feature.id);
    if (index == -1) {
      _features.add(restored);
    } else {
      _features[index] = restored;
    }
    _selectedFeature = restored;
    _isDirty = true;
    notifyListeners();
    unawaited(_persistRestore(restored, generation));
  }

  DrawingFeature _featureForUndo(DrawingFeature feature) {
    final status = feature.properties.syncStatus;
    final needsPush =
        status == SyncStatus.synced ||
        status == SyncStatus.pending_sync ||
        status == SyncStatus.deleted_local;
    return DrawingFeature(
      id: feature.id,
      geometry: feature.geometry,
      properties: feature.properties.copyWith(
        ativo: true,
        updatedAt: DateTime.now(),
        syncStatus: needsPush ? SyncStatus.pending_sync : status,
      ),
    );
  }

  Future<void> _persistRestore(DrawingFeature restored, int generation) async {
    if (_deleteGeneration[restored.id] != generation || _isDisposed) return;
    await _repository.saveFeature(restored);
    if (_isDisposed) return;
    await _refreshClientAreaIfCurrent(
      restored.id,
      restored.properties.clienteId,
      generation,
    );
  }

  Future<void> _refreshClientAreaIfCurrent(
    String id,
    String? clienteId,
    int generation,
  ) async {
    if (_deleteGeneration[id] != generation || _isDisposed) return;
    if (clienteId == null || clienteId.isEmpty) return;
    final totalAreaHa = await _repository.getTotalAreaByClienteId(clienteId);
    if (_deleteGeneration[id] != generation || _isDisposed) return;
    await _onClientAreaUpdate(clienteId, totalAreaHa);
  }

  // ===========================================================================
  // TOOL SELECTION
  // ===========================================================================

  void selectTool(String toolKey) {
    if (_isDisposed) return;

    final armAsTest = toolKey == 'teste';

    DrawingTool tool;
    switch (toolKey) {
      case 'teste':
      case 'polygon':
        tool = DrawingTool.polygon;
        break;
      case 'freehand':
        tool = DrawingTool.freehand;
        break;
      case 'pivot':
        tool = DrawingTool.pivot;
        break;
      case 'rectangle':
        tool = DrawingTool.rectangle;
        break;
      case 'circle':
        tool = DrawingTool.circle;
        break;
      case 'gps':
        // GPS Tracking é tratado separadamente — não mapeia para DrawingTool
        _sketchAsTest = false;
        startGpsTracking();
        return;
      default:
        tool = DrawingTool.none;
    }

    if (kDebugMode) {
      AppLogger.debug(
        'selectTool($toolKey) → $tool | estado: ${_stateMachine.currentState.name}',
        tag: 'DrawingController',
      );
    }

    // 🔧 FIX-AUDIT: Bloquear mudança de ferramenta durante drawing
    // Evita perda de trabalho do usuário sem aviso
    if (_stateMachine.currentState == DrawingState.drawing &&
        tool != DrawingTool.none) {
      if (kDebugMode) {
        AppLogger.debug(
          'selectTool bloqueado durante drawing state.',
          tag: 'DrawingController',
        );
      }
      _errorMessage =
          "Conclua ou cancele o desenho atual antes de trocar de ferramenta";
      notifyListeners();
      return;
    }

    // Sync with state machine
    if (tool != DrawingTool.none) {
      // 🔧 FIX-DRAW-FLOW-01: Resetar estado anterior se necessário
      // Se já estava em armed, permitir trocar ferramenta
      if (_stateMachine.currentState != DrawingState.idle) {
        _stateMachine.reset();
        if (kDebugMode) {
          AppLogger.debug(
            'Estado resetado para idle',
            tag: 'DrawingController',
          );
        }
      }
      _clearSketchState();
      _manualSketch = null;
      _reviewGeometrySnapshot = null;
      _intersectionWarningMessage = null;
      _reviewAreaHa = 0.0;
      _reviewPerimeterKm = 0.0;
      _holeCutFeatureId = null;
      _holeCutSketchBase = null;
      _selectedFeature = null;

      // 🔧 FIX-DRAW-REDSCREEN: startDrawing agora retorna bool, não lança
      final success = _stateMachine.startDrawing(tool);
      if (!success) {
        if (kDebugMode) {
          AppLogger.debug(
            'startDrawing falhou para $tool',
            tag: 'DrawingController',
          );
        }
        _stateMachine.reset();
        _interactionMode = DrawingInteraction.normal;
        notifyListeners();
        return;
      }

      // _clearSketchState acima desliga o flag. Religa só nesta armação.
      _sketchAsTest = armAsTest;

      _interactionMode =
          DrawingInteraction.normal; // Ensure mode is normal for drawing

      if (kDebugMode) {
        AppLogger.debug(
          'Estado após startDrawing: ${_stateMachine.currentState.name} | Ferramenta: ${_stateMachine.currentTool.name}',
          tag: 'DrawingController',
        );
      }
    } else {
      _stateMachine.cancel();
      _clearSketchState();
      _manualSketch = null;
      _reviewGeometrySnapshot = null;
      _intersectionWarningMessage = null;
      _reviewAreaHa = 0.0;
      _reviewPerimeterKm = 0.0;
      _holeCutFeatureId = null;
      _holeCutSketchBase = null;

      if (kDebugMode) {
        AppLogger.debug('Modo desenho desativado', tag: 'DrawingController');
      }
    }
    notifyListeners();
  }

  // ===========================================================================
  // BOOLEAN OPERATIONS FLOW (RT-DRAW-07)
  // ===========================================================================

  void cancelOperation({bool notify = true}) {
    if (isCuttingHole) {
      final restoreSketch =
          _holeCutFeatureId == kSketchHoleCutFeatureId &&
          _holeCutSketchBase != null;
      final sketchBase = _holeCutSketchBase;
      _clearSketchState();
      _manualSketch = null;
      _intersectionWarningMessage = null;
      _errorMessage = null;
      _holeCutFeatureId = null;
      _holeCutSketchBase = null;
      _stateMachine.cancel();
      if (restoreSketch && sketchBase != null) {
        _restorePolygonSketchFromHoleCut(sketchBase);
        _stateMachine.startDrawing(DrawingTool.polygon);
        _stateMachine.beginAddingPoints();
      } else if (_selectedFeature != null) {
        _stateMachine.startSelected();
      }
      if (notify) notifyListeners();
      return;
    }
    exitDrawingContext(notify: notify);
  }

  void clearSelection({bool disableMultiSelect = true}) {
    final hadSelection = hasSelection;
    if (!hadSelection) return;

    _selectedFeature = null;
    _selectedFeatureIds.clear();
    if (disableMultiSelect) {
      _multiSelectEnabled = false;
    }
    if (_stateMachine.currentState == DrawingState.selected) {
      _stateMachine.exitSelected();
    }
    notifyListeners();
  }

  /// Sai completamente do contexto de desenho atual e volta ao estado idle.
  ///
  /// Fonte única de verdade para:
  /// - cancelar operações transitórias
  /// - limpar seleção simples e multi-seleção
  /// - descartar edição temporária e preview
  /// - resetar a state machine para idle
  void exitDrawingContext({bool notify = true}) {
    if (_isDisposed) return;

    _gpsOrchestrator.cancelTracking();
    _gpsOrchestrator.clearReviewOrigin();
    _booleanOpsOrchestrator.clear();
    _importOrchestrator.clearPendingImportOrigin();

    _selectedFeature = null;
    _selectedFeatureIds.clear();
    _multiSelectEnabled = false;
    _holeCutFeatureId = null;
    _holeCutSketchBase = null;
    _editGeometry = null;
    _editGeometrySnapshotJson = null;
    _clearEditPivot();
    _history.clear();
    _previewGeometry = null;
    _reviewGeometrySnapshot = null;
    _reviewAreaHa = 0.0;
    _reviewPerimeterKm = 0.0;
    _manualSketch = null;
    _clearSketchState();
    _interactionMode = DrawingInteraction.normal;
    _errorMessage = null;
    _intersectionWarningMessage = null;
    _validationResult = const DrawingValidationResult.valid();
    _hasSelfIntersection = false;
    _intersectingSegmentIndices = {};
    _isSnapping = false;
    _isDraggingVertex = false;
    _draggedVertexIndex = null;
    _selectedSketchVertexIndex = null;
    _isDraggingSketchVertex = false;
    _selectedEditRingIndex = null;
    _selectedEditPointIndex = null;
    vertexDragPreview.clear();
    _stateMachine.cancel();
    if (notify) {
      notifyListeners();
    }
  }

  // ===========================================================================
  // GPS TRACKING (Sprint 5)
  // ===========================================================================

  Future<void> startGpsTracking() => _gpsOrchestrator.startGpsTracking();

  void pauseGpsTracking() => _gpsOrchestrator.pauseGpsTracking();

  void resumeGpsTracking() => _gpsOrchestrator.resumeGpsTracking();

  void undoLastGpsVertex() => _gpsOrchestrator.undoLastGpsVertex();

  void finalizeGpsTracking() => _gpsOrchestrator.finalizeGpsTracking();

  /// Para o stream GPS e mantém os vértices. Não fecha o anel.
  void stopGpsStreamKeepingVertices() =>
      _gpsOrchestrator.stopGpsStreamKeepingVertices();

  void addManualGpsPoint(LatLng point, {required double accuracyM}) =>
      _gpsOrchestrator.addManualGpsPoint(point, accuracyM: accuracyM);

  /// Called by the Map Widget to update the current manual drawing sketch
  void updateManualSketch(DrawingGeometry? geometry) {
    if (_interactionMode != DrawingInteraction.normal &&
        _interactionMode != DrawingInteraction.importing) {}

    // 🔧 FIX-DRAW-STATE: Blindagem contra transição inválida idle -> drawing
    // Se o estado estiver idle, significa que a ferramenta não foi selecionada
    // corretamente. Não processar o sketch para evitar transição inválida.
    if (_stateMachine.currentState == DrawingState.idle) {
      if (kDebugMode) {
        AppLogger.debug(
          'updateManualSketch ignorado em estado idle.',
          tag: 'DrawingController',
        );
      }
      return;
    }

    _manualSketch = geometry;

    // Detect state transition from ARMED to DRAWING
    if (_manualSketch != null &&
        _stateMachine.currentState == DrawingState.armed) {
      // 🔧 FIX-DRAW-REDSCREEN: Usar retorno booleano em vez de try-catch
      final success = _stateMachine.beginAddingPoints();
      if (!success && kDebugMode) {
        AppLogger.debug(
          'DRAW-ERROR: Falha ao transicionar armed -> drawing',
          tag: 'DrawingController',
        );
      }
    }

    // If sketch is cleared, go back to armed if we were drawing
    if (_manualSketch == null &&
        _stateMachine.currentState == DrawingState.drawing) {
      // Optionally handle cancel here or wait for user action
    }

    // Snap logic for manual sketch
    // Reset snap state
    _isSnapping = false;

    if (_manualSketch is DrawingPolygon) {
      final poly = _manualSketch as DrawingPolygon;
      final snappedCoords = poly.coordinates.map((ring) {
        return ring.map((p) => _snapIfClose(p)).toList();
      }).toList();
      _manualSketch = DrawingPolygon(coordinates: snappedCoords);
    }

    validateGeometry(_manualSketch);
    // We notify listeners so the UI updates metrics
    notifyListeners();
  }

  // ===========================================================================
  // EDITING FLOW (RT-DRAW-06)
  // ===========================================================================

  void startEditMode() {
    if (_selectedFeature == null) return;

    _clearEditPivot();
    // Delega deep copy ao DrawingVertexEditService
    final feature = _selectedFeature!;
    final cloned = _vertexService.cloneGeometry(feature.geometry);
    _editGeometry = _vertexService.normalizeForVertexEdit(cloned);
    if (feature.isPivot) {
      _seedEditPivotCircle();
    }
    _editGeometrySnapshotJson = _serializeGeometry(_editGeometry!);
    _history.clear();
    if (_editGeometry is DrawingPolygon) {
      _history.push(
        _geomToVertices(_editGeometry!),
        fullPolygonSnapshot: _editGeometry! as DrawingPolygon,
      );
    } else {
      _history.push(_geomToVertices(_editGeometry!));
    }

    // 🔧 FASE1-FIX-01: Garantir que os dois vetores só avançam juntos.
    // Se a SM rejeitar a transição, não setar interactionMode.
    final ok = _stateMachine.startEditing();
    if (!ok) {
      _clearEditPivot();
      if (kDebugMode) {
        AppLogger.debug(
          'startEditMode: SM rejeitou startEditing() — interactionMode não alterado',
          tag: 'DrawingController',
        );
      }
      return;
    }
    _interactionMode = DrawingInteraction.editing;
    assert(
      _stateVectorsAreConsistent(),
      'DrawingController.startEditMode: vetores de estado dessincronizados — '
      'SM=\${_stateMachine.currentState.name} interaction=\${_interactionMode.name}',
    );
    notifyListeners();
  }

  void cancelEdit() {
    _editGeometry = null;
    _editGeometrySnapshotJson = null;
    _clearEditPivot();
    _history.clear();
    _selectedEditRingIndex = null;
    _selectedEditPointIndex = null;
    _interactionMode = DrawingInteraction.normal;
    // 🔧 FASE3: Se feature ainda selecionada, volta para selected em vez de idle
    if (_selectedFeature != null) {
      _stateMachine.tryTransitionTo(DrawingState.selected);
    } else {
      _stateMachine.cancel();
    }
    assert(
      _stateVectorsAreConsistent(),
      'DrawingController.cancelEdit: vetores de estado dessincronizados — '
      'SM=\${_stateMachine.currentState.name} interaction=\${_interactionMode.name}',
    );
    notifyListeners();
  }

  Future<bool> saveEdit() async {
    // Force FULL validation on save
    if (_editGeometry != null) {
      validateGeometry(_editGeometry, forceFull: true);
      if (!_validationResult.isValid) {
        if (_isSelfIntersectionMessage(_validationResult.message)) {
          _intersectionWarningMessage =
              'Linhas se cruzam. Salve e ajuste os vértices depois.';
        } else {
          _errorMessage = _validationResult.message;
          notifyListeners();
          return false;
        }
      }
    }

    if (_selectedFeature != null && _editGeometry != null) {
      var geometryToSave = _editGeometry!;
      final original = _selectedFeature!.geometry;
      if (_vertexService.isSingleShellMultiPolygon(original) &&
          geometryToSave is DrawingPolygon) {
        geometryToSave = _vertexService.wrapAsSingleShellMultiPolygon(
          geometryToSave,
        );
      }
      final featureId = _selectedFeature!.id;
      final raioMetros = _selectedFeature!.isPivot
          ? _editPivotRadiusMeters
          : null;
      await updateFeature(
        featureId,
        newGeometry: geometryToSave,
        editorId: "sistema", // Placeholder, usually would be current user
        editorType: AuthorType.sistema,
        raioMetros: raioMetros,
      );
    }
    if (_isDisposed) return true;
    cancelEdit();
    return true;
  }

  void undoEdit() {
    final prev = _history.undo();
    if (prev != null) {
      _restoreEditGeometryFromHistory(prev);
      notifyListeners();
    }
  }

  /// Refaz a última operação desfeita no modo de edição de vértices.
  void redoEdit() {
    final next = _history.redo();
    if (next != null) {
      _restoreEditGeometryFromHistory(next);
      notifyListeners();
    }
  }

  void _restoreEditGeometryFromHistory(List<LatLng> vertices) {
    final full = _history.currentFullPolygon;
    if (full != null) {
      _editGeometry = _vertexService.cloneGeometry(full);
    } else {
      _editGeometry = _verticesToGeom(vertices, _editGeometry);
    }
    if (_selectedFeature?.isPivot == true) {
      _placeEditPivotHandlesFromGeometry();
    }
    _updateRealTimeIntersection();
    validateGeometry(_editGeometry);
  }

  void _clearEditPivot() {
    _editPivotCenter = null;
    _editPivotEdge = null;
    _editPivotRadiusMeters = null;
  }

  /// Pivô salvo entra em edição já como círculo. Centroide do anel, raio
  /// gravado (ou distância ao primeiro ponto) e borda no mesmo azimute.
  void _seedEditPivotCircle() {
    final geometry = _editGeometry;
    if (geometry is! DrawingPolygon || geometry.coordinates.isEmpty) return;
    final ring = geometry.coordinates.first;
    final openCount = _openRingCount(ring);
    if (openCount <= 0) return;

    final center = _centroidOfOpenRing(ring, openCount);
    final first = LatLng(ring.first[1], ring.first[0]);
    final distance = const Distance();
    final toFirst = distance.as(LengthUnit.Meter, center, first);
    final stored = _selectedFeature?.properties.raioMetros;
    final radius = (stored != null && stored > 0) ? stored : toFirst;
    if (radius <= 0) return;

    final bearing = toFirst < 0.05 ? 90.0 : distance.bearing(center, first);
    _editPivotCenter = center;
    _editPivotRadiusMeters = radius;
    _editPivotEdge = distance.offset(center, radius, bearing);
    _editGeometry = DrawingUtils.createPivotPolygon(center, radius);
  }

  /// Depois do undo/redo, as alças seguem o polígono restaurado.
  void _placeEditPivotHandlesFromGeometry() {
    final geometry = _editGeometry;
    if (geometry is! DrawingPolygon || geometry.coordinates.isEmpty) return;
    final ring = geometry.coordinates.first;
    final openCount = _openRingCount(ring);
    if (openCount <= 0) return;

    final center = _centroidOfOpenRing(ring, openCount);
    final first = LatLng(ring.first[1], ring.first[0]);
    final distance = const Distance();
    final radius = distance.as(LengthUnit.Meter, center, first);
    final bearing = radius < 0.05 ? 90.0 : distance.bearing(center, first);
    _editPivotCenter = center;
    if (radius <= 0) return;
    _editPivotRadiusMeters = radius;
    _editPivotEdge = distance.offset(center, radius, bearing);
  }

  int _openRingCount(List<List<double>> ring) {
    if (ring.isEmpty) return 0;
    if (ring.length >= 2) {
      final first = ring.first;
      final last = ring.last;
      if ((first[0] - last[0]).abs() < 1e-9 &&
          (first[1] - last[1]).abs() < 1e-9) {
        return ring.length - 1;
      }
    }
    return ring.length;
  }

  LatLng _centroidOfOpenRing(List<List<double>> ring, int count) {
    var lat = 0.0;
    var lng = 0.0;
    for (var i = 0; i < count; i++) {
      lng += ring[i][0];
      lat += ring[i][1];
    }
    return LatLng(lat / count, lng / count);
  }

  /// Arrasta o centro na edição: o raio e o azimute da borda ficam.
  void moveEditPivotCenter(LatLng newCenter) {
    if (_isDisposed) return;
    if (_stateMachine.currentState != DrawingState.editing) return;
    if (_selectedFeature?.isPivot != true) return;
    if (_editPivotCenter == null) return;

    final radius = _editPivotRadiusMeters;
    final edge = _editPivotEdge;
    if (edge == null || radius == null || radius <= 0) {
      _editPivotCenter = newCenter;
      _notify();
      return;
    }

    final distance = const Distance();
    final bearing = distance.bearing(_editPivotCenter!, edge);
    _editPivotCenter = newCenter;
    _editPivotEdge = distance.offset(newCenter, radius, bearing);
    _editPivotRadiusMeters = radius;
    _editGeometry = DrawingUtils.createPivotPolygon(newCenter, radius);
    _updateRealTimeIntersection();
    _notify();
  }

  /// Arrasta a borda na edição: só o raio muda. O centro fica parado.
  void updateEditPivotEdge(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentState != DrawingState.editing) return;
    if (_selectedFeature?.isPivot != true) return;
    final center = _editPivotCenter;
    if (center == null) return;

    final radius = _distanceMeters(center, point);
    if (radius <= 0) return;
    _editPivotEdge = point;
    _editPivotRadiusMeters = radius;
    _editGeometry = DrawingUtils.createPivotPolygon(center, radius);
    _updateRealTimeIntersection();
    _notify();
  }

  /// Fim do arraste do pivô em edição. Empurra o histórico uma vez.
  void finishEditPivotGesture() {
    if (_isDisposed) return;
    if (_stateMachine.currentState != DrawingState.editing) return;
    if (_selectedFeature?.isPivot != true) return;
    _pushEditPivotHistory();
    validateGeometry(_editGeometry);
    _notify();
  }

  void _pushEditPivotHistory() {
    final geometry = _editGeometry;
    if (geometry is! DrawingPolygon) return;
    final vertices = _geomToVertices(geometry);
    final current = _history.current;
    if (current != null &&
        current.length == vertices.length &&
        _editPivotVerticesMatch(current, vertices)) {
      return;
    }
    _history.push(vertices, fullPolygonSnapshot: geometry);
  }

  bool _editPivotVerticesMatch(List<LatLng> a, List<LatLng> b) {
    for (var i = 0; i < a.length; i++) {
      if ((a[i].latitude - b[i].latitude).abs() > 1e-10 ||
          (a[i].longitude - b[i].longitude).abs() > 1e-10) {
        return false;
      }
    }
    return true;
  }

  /// Desfaz o último vértice adicionado no modo de desenho livre.
  void undoDrawingPoint() {
    if (_isDisposed) return;

    switch (_stateMachine.currentTool) {
      case DrawingTool.freehand:
        if (_freehandPoints.isEmpty) return;
        _freehandPoints.clear();
        _freehandStrokeActive = false;
      case DrawingTool.pivot:
        if (_pivotPreviewEdge != null) {
          _pivotPreviewEdge = null;
          _pivotRadiusMeters = null;
          _pivotRadiusFinalized = false;
          _pivotAdjustUiVisible = false;
        } else if (_pivotCenter != null) {
          _pivotCenter = null;
          _pivotAdjustUiVisible = false;
        } else {
          return;
        }
      case DrawingTool.polygon:
      default:
        if (_currentPoints.isEmpty) return;
        _currentPoints.removeLast();
        if (_selectedSketchVertexIndex != null &&
            _selectedSketchVertexIndex! >= _currentPoints.length) {
          _selectedSketchVertexIndex = null;
          _isDraggingSketchVertex = false;
        }
    }

    revertToIdleIfDrawingSketchEmpty();
    notifyListeners();
  }

  /// Sketch vazio em `drawing`: volta a [DrawingState.idle].
  /// No recorte interno, rearma o polígono para o furo continuar armado.
  void revertToIdleIfDrawingSketchEmpty() {
    final hasSketch =
        _currentPoints.isNotEmpty ||
        _freehandPoints.isNotEmpty ||
        _pivotCenter != null;
    if (!hasSketch && _stateMachine.currentState == DrawingState.drawing) {
      _stateMachine.cancel();
      _errorMessage = null;
      if (isCuttingHole) {
        _stateMachine.startDrawing(DrawingTool.polygon);
      }
    }
  }

  // ─── Helpers de conversão geometria ↔ vértices ────────────────────────────────
  List<LatLng> _geomToVertices(DrawingGeometry geom) {
    if (geom is DrawingPolygon && geom.coordinates.isNotEmpty) {
      return geom.coordinates.first.map((p) => LatLng(p[1], p[0])).toList();
    }
    return [];
  }

  DrawingGeometry _verticesToGeom(
    List<LatLng> vertices,
    DrawingGeometry? reference,
  ) {
    final ring = vertices
        .map((p) => <double>[p.longitude, p.latitude])
        .toList();
    // Se o último ponto não fecha o anel, fechar
    if (ring.isNotEmpty) {
      final first = ring.first;
      final last = ring.last;
      if ((first[0] - last[0]).abs() > 1e-9 ||
          (first[1] - last[1]).abs() > 1e-9) {
        ring.add(List<double>.from(first));
      }
    }
    return DrawingPolygon(coordinates: [ring]);
  }

  /// Attempts to find a feature at the given coordinate.
  DrawingFeature? findFeatureAt(LatLng point) {
    // Iterate in reverse to pick top-most feature
    for (var i = _features.length - 1; i >= 0; i--) {
      final f = _features[i];
      if (!f.properties.ativo) continue;

      if (f.geometry is DrawingPolygon) {
        if (_isPointInFeaturePolygon(point, f.geometry as DrawingPolygon)) {
          return f;
        }
      } else if (f.geometry is DrawingMultiPolygon) {
        final multi = f.geometry as DrawingMultiPolygon;
        for (final polyCoords in multi.coordinates) {
          if (polyCoords.isEmpty) continue;
          if (_isPointInFeaturePolygon(
            point,
            DrawingPolygon(coordinates: polyCoords),
          )) {
            return f;
          }
        }
      }
    }
    return null;
  }

  /// Talhão (não teste, zona nem buffer) sob o ponto, para pré-preencher
  /// produtor, fazenda e área de quem marca algo dentro dele.
  DrawingFeature? findTalhaoAt(LatLng point) {
    for (var i = _features.length - 1; i >= 0; i--) {
      final f = _features[i];
      if (!f.properties.ativo || f.properties.tipo != DrawingType.talhao) {
        continue;
      }
      final geometry = f.geometry;
      final parts = geometry is DrawingPolygon
          ? [geometry.coordinates]
          : geometry is DrawingMultiPolygon
          ? geometry.coordinates
          : const <List<List<List<double>>>>[];
      for (final rings in parts) {
        if (rings.isEmpty) continue;
        if (_isPointInFeaturePolygon(
          point,
          DrawingPolygon(coordinates: rings),
        )) {
          return f;
        }
      }
    }
    return null;
  }

  /// Teste sob o ponto. Tem prioridade sobre o talhão que ele cobre, porque o
  /// mapa desenha o teste por cima (o interior é transparente).
  DrawingFeature? findTesteAt(LatLng point) {
    for (var i = _features.length - 1; i >= 0; i--) {
      final f = _features[i];
      if (!f.properties.ativo || f.properties.tipo != DrawingType.teste) {
        continue;
      }
      final geometry = f.geometry;
      final parts = geometry is DrawingPolygon
          ? [geometry.coordinates]
          : geometry is DrawingMultiPolygon
          ? geometry.coordinates
          : const <List<List<List<double>>>>[];
      for (final rings in parts) {
        if (rings.isEmpty) continue;
        if (_isPointInFeaturePolygon(
          point,
          DrawingPolygon(coordinates: rings),
        )) {
          return f;
        }
      }
    }
    return null;
  }

  bool _isPointInFeaturePolygon(LatLng point, DrawingPolygon poly) {
    if (poly.coordinates.isEmpty) return false;

    if (!DrawingUtils.isPointInPolygon(point, poly.coordinates.first)) {
      return false;
    }

    if (poly.coordinates.length > 1) {
      for (var j = 1; j < poly.coordinates.length; j++) {
        if (DrawingUtils.isPointInPolygon(point, poly.coordinates[j])) {
          return false;
        }
      }
    }
    return true;
  }

  // ===========================================================================
  // GRUPOS
  // No futuro, isso viria de um repository dedicado
  final List<String> _groups = [
    'Soja 2025/26',
    'Milho 2024',
    'Algodão Safra 1',
  ];
  List<String> get groups => List.unmodifiable(_groups);

  void createGroup(String name) {
    if (!_groups.contains(name)) {
      _groups.add(name);
      notifyListeners();
    }
  }

  // ===========================================================================
  // DRAWING FLOW
  // ===========================================================================

  /// Durante edição de vértices: persiste [_editGeometry] no talhão em memória,
  /// encerra edição em [DrawingState.selected] e abre [startHoleCut].
  Future<void> startHoleCutFromEdit() async {
    if (_isDisposed) return;
    if (_stateMachine.currentState != DrawingState.editing) {
      startHoleCut();
      return;
    }
    if (!await saveEdit()) return;
    if (_isDisposed) return;
    startHoleCut();
  }

  /// Recorte interno durante sketch de polígono novo (antes de revisão/salvar).
  void startHoleCutFromDrawing() {
    if (_isDisposed) return;
    if (!canStartHoleCutFromSketch) {
      _errorMessage = 'Feche o polígono para recortar';
      notifyListeners();
      return;
    }
    final outer = buildSketchLiveGeometry();
    if (outer == null) {
      _errorMessage = 'Feche o polígono para recortar';
      notifyListeners();
      return;
    }
    _holeCutSketchBase = DrawingUtils.normalizeGeometry(outer);
    _holeCutFeatureId = kSketchHoleCutFeatureId;
    _intersectionWarningMessage = null;
    _errorMessage = null;
    _clearSketchState();
    _manualSketch = null;
    _interactionMode = DrawingInteraction.normal;

    if (_stateMachine.currentState == DrawingState.drawing) {
      _stateMachine.cancel();
    }

    final started = _stateMachine.startDrawing(DrawingTool.polygon);
    if (!started) {
      _holeCutFeatureId = null;
      _holeCutSketchBase = null;
      _errorMessage = 'Não foi possível iniciar o recorte.';
      notifyListeners();
      return;
    }
    notifyListeners();
  }

  /// Quantidade de anéis internos (furos) na geometria em edição.
  int get editHoleRingCount {
    final geometry = _editGeometry;
    if (geometry is! DrawingPolygon) return 0;
    return geometry.coordinates.length > 1
        ? geometry.coordinates.length - 1
        : 0;
  }

  /// Indica se o usuário pode excluir um furo na edição atual.
  bool get canRemoveHoleRing {
    final geometry = _editGeometry;
    if (geometry is! DrawingPolygon) return false;
    if (geometry.coordinates.length <= 1) return false;
    final selectedRing = _selectedEditRingIndex;
    if (selectedRing != null && selectedRing > 0) {
      return selectedRing < geometry.coordinates.length;
    }
    return geometry.coordinates.length == 2;
  }

  /// Abre o recorte interno do talhão selecionado.
  ///
  /// Compõe transições já válidas: selected → idle → armed.
  /// Não chama [selectTool] nem [exitDrawingContext] — os dois zeram a seleção.
  void startHoleCut() {
    if (_isDisposed) return;

    final selected = _selectedFeature;
    final geometry = selected?.geometry;
    final canCut =
        geometry is DrawingPolygon || geometry is DrawingMultiPolygon;
    if (selected == null || !canCut) {
      _errorMessage = 'Selecione um talhão para recortar';
      notifyListeners();
      return;
    }

    _holeCutSketchBase = null;
    _holeCutFeatureId = selected.id;
    _clearSketchState();
    _manualSketch = null;
    _intersectionWarningMessage = null;
    _errorMessage = null;
    _hasSelfIntersection = false;
    _intersectingSegmentIndices = {};
    _interactionMode = DrawingInteraction.normal;

    if (_stateMachine.currentState == DrawingState.selected) {
      _stateMachine.exitSelected();
    } else if (_stateMachine.currentState != DrawingState.idle) {
      _stateMachine.cancel();
    }

    final started = _stateMachine.startDrawing(DrawingTool.polygon);
    if (!started) {
      _holeCutFeatureId = null;
      _holeCutSketchBase = null;
      _errorMessage = 'Selecione um talhão para recortar';
      notifyListeners();
      return;
    }
    notifyListeners();
  }

  /// Completa o desenho manual e entra em modo de revisão.
  /// No recorte, grava o furo no mesmo talhão e volta para selected.
  void completeDrawing() {
    if (isCuttingHole) {
      unawaited(_confirmHoleCut());
      return;
    }
    final geometrySnapshot = liveGeometry;
    if (_stateMachine.currentState == DrawingState.drawing) {
      if (_closedRingCrosses()) {
        final geom = liveGeometry;
        if (geom is DrawingPolygon) {
          _intersectingSegmentIndices =
              DrawingUtils.findSelfIntersectingSegments(geom);
          _hasSelfIntersection = _intersectingSegmentIndices.isNotEmpty;
        }
        _intersectionWarningMessage =
            'Linhas se cruzam. Ajuste os vértices e confirme de novo.';
        _errorMessage = null;
        notifyListeners();
        return;
      }
      final success = _stateMachine.completeDrawing();
      if (success) {
        _reviewGeometrySnapshot = geometrySnapshot;
        _captureReviewMetrics(geometrySnapshot);
        validateGeometry(liveGeometry);
        _intersectionWarningMessage = null;
        notifyListeners();
      }
    }
  }

  Future<void> _confirmHoleCut() async {
    if (_stateMachine.currentState != DrawingState.drawing) return;

    final target = _holeCutFeature;
    final hole = buildSketchLiveGeometry();
    final ring = hole is DrawingPolygon && hole.coordinates.isNotEmpty
        ? hole.coordinates.first
        : const <List<double>>[];
    DrawingGeometry? result;
    if (target != null &&
        target.id == _holeCutFeatureId &&
        hole != null &&
        ring.length >= 4) {
      result = DrawingUtils.tryAddHole(target.geometry, hole);
    }

    if (result == null || target == null) {
      _intersectionWarningMessage = 'O recorte precisa ficar dentro do talhão.';
      _errorMessage = null;
      notifyListeners();
      return;
    }

    if (target.id == kSketchHoleCutFeatureId) {
      final normalized = DrawingUtils.normalizeGeometry(result);
      _holeCutFeatureId = null;
      _holeCutSketchBase = null;
      _clearSketchState();
      _manualSketch = normalized;
      _reviewGeometrySnapshot = normalized;
      _captureReviewMetrics(normalized);
      _intersectionWarningMessage = null;
      _errorMessage = null;
      validateGeometry(normalized);
      final transitioned = _stateMachine.currentState == DrawingState.drawing
          ? _stateMachine.completeDrawing()
          : _stateMachine.startDrawing(DrawingTool.polygon) &&
                _stateMachine.beginAddingPoints() &&
                _stateMachine.completeDrawing();
      if (!transitioned && kDebugMode) {
        AppLogger.debug(
          'Sketch hole cut: falha ao entrar em reviewing',
          tag: 'DrawingController',
        );
      }
      notifyListeners();
      return;
    }

    final pending = updateFeature(
      target.id,
      newGeometry: result,
      editorId: 'sistema',
      editorType: AuthorType.sistema,
    );
    _holeCutFeatureId = null;
    _holeCutSketchBase = null;
    _clearSketchState();
    _manualSketch = null;
    _intersectionWarningMessage = null;
    _stateMachine.cancel();
    if (_selectedFeature != null) {
      _stateMachine.startSelected();
    }
    notifyListeners();
    await pending;
  }

  /// Atualiza propriedades específicas de uma feature
  void updateFeatureProperties(String id, {String? grupo, int? cor}) {
    final index = _features.indexWhere((f) => f.id == id);
    if (index == -1) return;

    final feature = _features[index];
    final updatedProperties = feature.properties.copyWith(
      grupo: grupo,
      cor: cor,
      updatedAt: DateTime.now(),
    );

    final updatedFeature = DrawingFeature(
      id: feature.id,
      geometry: feature.geometry,
      properties: updatedProperties,
    );

    _features[index] = updatedFeature;

    if (_selectedFeature?.id == id) {
      _selectedFeature = updatedFeature;
    }

    notifyListeners();
  }

  // ===========================================================================
  // IMPORT FLOW
  // ===========================================================================

  void startImportMode() {
    _importOrchestrator.startImportMode();
  }

  Future<void> pickImportFile() => _importOrchestrator.pickImportFile();

  // ===========================================================================
  // BOOLEAN OPERATIONS FLOW (RT-DRAW-07)
  // ===========================================================================

  void startUnionMode() => _booleanOpsOrchestrator.startUnionMode();

  void startDifferenceMode() => _booleanOpsOrchestrator.startDifferenceMode();

  void startIntersectionMode() =>
      _booleanOpsOrchestrator.startIntersectionMode();

  void onFeatureTapped(DrawingFeature feature) =>
      _booleanOpsOrchestrator.onFeatureTapped(feature);

  void confirmBooleanOp() => _booleanOpsOrchestrator.confirmBooleanOp();

  void confirmImport() {
    _importOrchestrator.confirmImport();
    if (_stateMachine.currentState == DrawingState.reviewing) {
      _captureReviewMetrics(liveGeometry);
      if (_isImportedOrigin(pendingImportOrigin) &&
          _isImportedWarningMessage(_validationResult.message)) {
        _intersectionWarningMessage = _importWarningMessageFor(
          _validationResult.message,
        );
      } else if (_isSelfIntersectionMessage(_validationResult.message)) {
        _intersectionWarningMessage =
            'Linhas se cruzam. Salve e edite os vértices depois.';
      } else {
        _intersectionWarningMessage = null;
      }
    }
  }

  void confirmImportForced() {
    confirmImport();
  }

  // Helper for snapping
  List<double> _snapIfClose(List<double> p) {
    final latlng = LatLng(p[1], p[0]);
    // Snap to OTHER features (exclude selected if editing)
    final others = _features
        .where((f) => f.id != _selectedFeature?.id)
        .toList();
    final snapped = DrawingUtils.snapPoint(latlng, others);

    if (snapped != latlng) {
      _isSnapping = true;
    }

    return [snapped.longitude, snapped.latitude];
  }

  String _serializeGeometry(DrawingGeometry geometry) {
    final normalized = DrawingUtils.normalizeGeometry(
      _vertexService.cloneGeometry(geometry),
    );
    return jsonEncode(normalized.toJson());
  }
}

class _VersionCollapse {
  const _VersionCollapse({required this.kept, required this.stale});

  final List<DrawingFeature> kept;
  final List<DrawingFeature> stale;
}
