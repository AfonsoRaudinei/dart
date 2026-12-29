part of 'drawing_controller.dart';

/// Estado operacional por ferramenta — não usar `_currentPoints` como modelo universal.
extension DrawingControllerSketch on DrawingController {
  List<LatLng> get freehandTrail => List.unmodifiable(_freehandPoints);

  bool get isFreehandStrokeActive => _freehandStrokeActive;

  /// Edição de pivô salvo. O sketch usa os campos próprios.
  bool get isEditingPivot =>
      _stateMachine.currentState == DrawingState.editing &&
      _editPivotCenter != null;

  LatLng? get pivotCenter => isEditingPivot ? _editPivotCenter : _pivotCenter;

  LatLng? get pivotEdgePoint =>
      isEditingPivot ? _editPivotEdge : _pivotPreviewEdge;

  bool get pivotRadiusFinalized => isEditingPivot
      ? (_editPivotRadiusMeters ?? 0) > 0
      : _pivotRadiusFinalized;

  double? get pivotRadiusMeters =>
      isEditingPivot ? _editPivotRadiusMeters : _pivotRadiusMeters;

  /// Cruz de ajuste: sempre na edição de pivô salvo; no sketch após toque no círculo.
  bool get pivotAdjustUiVisible =>
      isEditingPivot || _pivotAdjustUiVisible;

  bool get isPivotHandleDragging => _isPivotHandleDragging;

  /// Trava o pan do mapa enquanto o pivô está sendo ajustado (não arrasta o mapa).
  bool get locksMapDragForPivot =>
      isEditingPivot ||
      (_stateMachine.currentTool == DrawingTool.pivot &&
          _stateMachine.currentState == DrawingState.drawing &&
          _pivotCenter != null &&
          ((_pivotRadiusFinalized && pivotAdjustUiVisible) ||
              _isPivotHandleDragging));

  int get polygonVertexCount => _currentPoints.length;

  int get freehandPointCount => _freehandPoints.length;

  String? get pendingDrawingSubtipo {
    if (_stateMachine.currentState != DrawingState.reviewing) return null;
    if (_stateMachine.currentTool == DrawingTool.pivot) return 'pivo';
    return null;
  }

  double? get pendingDrawingRaioMetros {
    if (_stateMachine.currentState != DrawingState.reviewing) return null;
    return _pivotRadiusMeters;
  }

  bool get canFinishDrawing {
    switch (_stateMachine.currentTool) {
      case DrawingTool.polygon:
        return _currentPoints.length >= 3;
      case DrawingTool.freehand:
        return !_freehandStrokeActive && _freehandPoints.length >= 3;
      case DrawingTool.pivot:
        return _pivotRadiusFinalized &&
            _pivotCenter != null &&
            (_pivotRadiusMeters ?? 0) > 0;
      default:
        return liveGeometry != null;
    }
  }

  String get finishDrawingHint {
    switch (_stateMachine.currentTool) {
      case DrawingTool.polygon:
        return 'Adicione pelo menos 3 pontos para criar um polígono';
      case DrawingTool.freehand:
        if (_freehandStrokeActive) {
          return 'Solte o dedo para concluir o traçado';
        }
        return 'Desenhe uma área contínua no mapa';
      case DrawingTool.pivot:
        if (_pivotCenter == null) {
          return 'Toque no mapa para definir o centro do pivô';
        }
        if (!_pivotRadiusFinalized || (_pivotRadiusMeters ?? 0) <= 0) {
          return 'Toque ou arraste para definir o raio';
        }
        if (!_pivotAdjustUiVisible) {
          return 'Toque dentro do pivô para exibir a cruz de ajuste';
        }
        return 'Arraste a cruz para mover o centro ou o ponto na borda para o raio';
      default:
        return 'Geometria inválida para finalizar';
    }
  }

  void _clearSketchState() {
    _currentPoints.clear();
    _freehandPoints.clear();
    _freehandStrokeActive = false;
    _pivotCenter = null;
    _pivotPreviewEdge = null;
    _pivotRadiusFinalized = false;
    _pivotRadiusMeters = null;
    _pivotAdjustUiVisible = false;
    _isPivotHandleDragging = false;
    _selectedSketchVertexIndex = null;
    _isDraggingSketchVertex = false;
    _sketchAsTest = false;
  }

  /// Seleciona vértice do polígono em andamento para ajuste mid-draw.
  bool selectSketchVertex(int index) {
    if (_isDisposed) return false;
    if (_stateMachine.currentTool != DrawingTool.polygon) return false;
    if (!_canAcceptSketchInput()) return false;
    if (index < 0 || index >= _currentPoints.length) return false;

    _selectedSketchVertexIndex = index;
    _notify();
    return true;
  }

  void clearSketchVertexSelection() {
    if (_selectedSketchVertexIndex == null && !_isDraggingSketchVertex) {
      return;
    }
    _selectedSketchVertexIndex = null;
    _isDraggingSketchVertex = false;
    _notify();
  }

  /// Hit-test por proximidade para vértices do sketch (fallback via onTap do mapa).
  /// Toque no mapa durante sketch de polígono: aresta vs vértice em pixels.
  bool applySketchMapTap(LatLng tap, MapCamera camera) {
    if (_isDisposed) return false;
    if (_stateMachine.currentTool != DrawingTool.polygon) return false;
    if (!_canAcceptSketchInput()) return false;
    if (_currentPoints.length < 2) return false;

    final vertexPx = DrawingUtils.editVertexHitPx;
    final edgePx = DrawingUtils.editEdgeHitPx;
    final edgeHit = _findSketchEdgeNearestPixels(camera, tap, edgePx);
    final vertexHit = _findSketchVertexNearestPixels(camera, tap, vertexPx);

    if (edgeHit != null && vertexHit != null) {
      final nearEdgeEndpoint = _isSketchEdgeEndpointNearTap(
        camera,
        tap,
        edgeHit.segment,
        vertexPx,
      );
      if (!nearEdgeEndpoint && edgeHit.distancePx < vertexHit.distancePx) {
        insertSketchVertex(edgeHit.segment, edgeHit.point);
        return true;
      }
      selectSketchVertex(vertexHit.index);
      return true;
    }
    if (vertexHit != null) {
      selectSketchVertex(vertexHit.index);
      return true;
    }
    if (edgeHit != null) {
      insertSketchVertex(edgeHit.segment, edgeHit.point);
      return true;
    }
    return false;
  }

  void insertSketchVertex(int segmentIndex, LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.polygon) return;
    if (!_canAcceptSketchInput()) return;
    final lastOpen = _currentPoints.length - 2;
    final includesClose = _currentPoints.length >= 3;
    final maxSegment = includesClose ? _currentPoints.length - 1 : lastOpen;
    if (segmentIndex < 0 || segmentIndex > maxSegment) return;
    _currentPoints.insert(segmentIndex + 1, point);
    _selectedSketchVertexIndex = segmentIndex + 1;
    _updateRealTimeIntersection();
    _notify();
  }

  /// Remove o vértice [index] do polígono em andamento.
  ///
  /// Sketch vazio volta a idle. Retorna true quando removeu.
  bool removeSketchVertex(int index) {
    if (_isDisposed) return false;
    if (_stateMachine.currentTool != DrawingTool.polygon) return false;
    if (!_canAcceptSketchInput()) return false;
    if (index < 0 || index >= _currentPoints.length) return false;

    _currentPoints.removeAt(index);
    _selectedSketchVertexIndex = null;
    _isDraggingSketchVertex = false;
    _updateRealTimeIntersection();
    revertToIdleIfDrawingSketchEmpty();
    _notify();
    return true;
  }

  ({int index, double distancePx})? _findSketchVertexNearestPixels(
    MapCamera camera,
    LatLng tap,
    double maxPx,
  ) {
    int? best;
    var closestPx = maxPx;
    for (var i = 0; i < _currentPoints.length; i++) {
      final distPx = DrawingUtils.vertexDistancePixels(
        camera,
        _currentPoints[i],
        tap,
      );
      if (distPx <= closestPx) {
        closestPx = distPx;
        best = i;
      }
    }
    if (best == null) return null;
    return (index: best, distancePx: closestPx);
  }

  ({int segment, LatLng point, double distancePx})?
  _findSketchEdgeNearestPixels(MapCamera camera, LatLng tap, double maxPx) {
    int? bestSegment;
    LatLng? bestPoint;
    var closestPx = maxPx;
    final points = _currentPoints;
    final segmentCount = points.length >= 3 ? points.length : points.length - 1;
    for (var i = 0; i < segmentCount; i++) {
      final start = points[i];
      final end = i == points.length - 1 ? points.first : points[i + 1];
      final hit = DrawingUtils.closestPointOnSegmentPixels(
        camera,
        tap,
        start,
        end,
      );
      if (DrawingUtils.vertexDistancePixels(camera, hit.point, start) <
              DrawingUtils.editEdgeEndpointCapPx ||
          DrawingUtils.vertexDistancePixels(camera, hit.point, end) <
              DrawingUtils.editEdgeEndpointCapPx) {
        continue;
      }
      if (hit.distancePx <= closestPx) {
        closestPx = hit.distancePx;
        bestSegment = i;
        bestPoint = hit.point;
      }
    }
    if (bestSegment == null || bestPoint == null) return null;
    return (segment: bestSegment, point: bestPoint, distancePx: closestPx);
  }

  bool _isSketchEdgeEndpointNearTap(
    MapCamera camera,
    LatLng tap,
    int segmentIndex,
    double maxPx,
  ) {
    if (segmentIndex < 0 || segmentIndex >= _currentPoints.length) return false;
    final start = _currentPoints[segmentIndex];
    final end = segmentIndex == _currentPoints.length - 1
        ? _currentPoints.first
        : _currentPoints[segmentIndex + 1];
    return DrawingUtils.vertexDistancePixels(camera, start, tap) <= maxPx ||
        DrawingUtils.vertexDistancePixels(camera, end, tap) <= maxPx;
  }

  int? findSketchVertexIndexNear(LatLng tap, double toleranceMeters) {
    if (_stateMachine.currentTool != DrawingTool.polygon) return null;
    if (!_canAcceptSketchInput()) return null;
    if (_currentPoints.isEmpty) return null;

    int? closest;
    var closestDist = toleranceMeters;
    for (var i = 0; i < _currentPoints.length; i++) {
      final dist = _distanceMeters(_currentPoints[i], tap);
      if (dist <= closestDist) {
        closestDist = dist;
        closest = i;
      }
    }
    return closest;
  }

  /// Move vértice do sketch (permanece em [DrawingState.drawing]).
  bool moveSketchVertex(int index, LatLng newPos) {
    if (_isDisposed) return false;
    if (_stateMachine.currentTool != DrawingTool.polygon) return false;
    if (_stateMachine.currentState != DrawingState.drawing &&
        _stateMachine.currentState != DrawingState.armed) {
      return false;
    }
    if (index < 0 || index >= _currentPoints.length) return false;

    _currentPoints[index] = newPos;
    _selectedSketchVertexIndex = index;
    _updateRealTimeIntersection();
    _notify();
    return true;
  }

  void beginSketchVertexDrag(int index) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.polygon) return;
    if (!_canAcceptSketchInput()) return;
    if (index < 0 || index >= _currentPoints.length) return;
    // Sem notify: o EditLayer usa setState local durante o pan.
    _selectedSketchVertexIndex = index;
    _isDraggingSketchVertex = true;
  }

  void endSketchVertexDrag() {
    if (!_isDraggingSketchVertex && _selectedSketchVertexIndex == null) return;
    _isDraggingSketchVertex = false;
    _notify();
  }

  bool _ensureDrawingStarted() {
    if (_stateMachine.currentState == DrawingState.armed) {
      return _stateMachine.beginAddingPoints();
    }
    return _stateMachine.currentState == DrawingState.drawing;
  }

  DrawingGeometry? _buildPolygonLiveGeometry() {
    if (_currentPoints.isEmpty) return null;
    if (_currentPoints.length < 2) return null;

    final ring = _currentPoints
        .map((p) => <double>[p.longitude, p.latitude])
        .toList();

    if (_currentPoints.length >= 3) {
      final first = ring.first;
      final last = ring.last;
      final needsClosure =
          (first[0] - last[0]).abs() > 1e-9 ||
          (first[1] - last[1]).abs() > 1e-9;
      if (needsClosure) {
        ring.add(List<double>.from(first));
      }
    }

    return DrawingPolygon(coordinates: [ring]);
  }

  DrawingGeometry? _buildFreehandLiveGeometry() {
    if (_freehandPoints.length < 3 || _freehandStrokeActive) return null;
    return _buildClosedFreehandPolygon();
  }

  DrawingPolygon _buildClosedFreehandPolygon() {
    final ring = _freehandPoints
        .map((p) => <double>[p.longitude, p.latitude])
        .toList();
    final raw = DrawingPolygon(coordinates: [ring]);
    final DrawingGeometry simplified = DrawingUtils.simplifyFreehandPolygon(raw);
    if (simplified is DrawingPolygon) {
      return DrawingUtils.normalizeGeometry(simplified) as DrawingPolygon;
    }
    return DrawingUtils.normalizeGeometry(raw) as DrawingPolygon;
  }

  DrawingGeometry? _buildPivotLiveGeometry() {
    if (_pivotCenter == null || _pivotPreviewEdge == null) return null;
    final radius =
        _pivotRadiusMeters ??
        _distanceMeters(_pivotCenter!, _pivotPreviewEdge!);
    if (radius <= 0) return null;
    return DrawingUtils.createPivotPolygon(_pivotCenter!, radius);
  }

  double _distanceMeters(LatLng a, LatLng b) {
    return const Distance().as(LengthUnit.Meter, a, b);
  }

  void _appendPointWithMinDistance(List<LatLng> target, LatLng point) {
    if (target.isNotEmpty) {
      final last = target.last;
      if (_distanceMeters(last, point) <
          DrawingUtils.toleranciaMinDistanciaVertice) {
        return;
      }
    }
    target.add(point);
  }

  String _instructionForActiveTool() {
    switch (_stateMachine.currentTool) {
      case DrawingTool.polygon:
        final pointCount = _currentPoints.length;
        if (pointCount == 0) {
          return 'Toque no mapa para iniciar o polígono';
        }
        if (_isSnapping) return '⚡ Ponto ajustado (snap)';
        if (pointCount < 3) {
          return 'Continue tocando para fechar o polígono';
        }
        return 'Toque para continuar ou no ponto inicial para fechar';
      case DrawingTool.freehand:
        if (_freehandStrokeActive) {
          return 'Mantenha o dedo pressionado e trace a área';
        }
        if (_freehandPoints.length >= 3) {
          return 'Toque em Concluir para revisar a área';
        }
        return 'Pressione e arraste no mapa para desenhar livremente';
      case DrawingTool.pivot:
        if (_pivotCenter == null) {
          return 'Toque no mapa para definir o centro do pivô';
        }
        if (!_pivotRadiusFinalized || (_pivotRadiusMeters ?? 0) <= 0) {
          return 'Toque ou arraste para definir o raio';
        }
        if (!_pivotAdjustUiVisible) {
          return 'Toque dentro do pivô para exibir a cruz de ajuste';
        }
        return 'Arraste a cruz para mover o centro ou o ponto na borda para o raio';
      default:
        return 'Toque no mapa para iniciar o desenho';
    }
  }

  void appendPolygonPoint(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.polygon &&
        _stateMachine.currentTool != DrawingTool.rectangle &&
        _stateMachine.currentTool != DrawingTool.circle) {
      return;
    }
    if (!_canAcceptSketchInput()) return;
    if (!_ensureDrawingStarted()) return;

    _currentPoints.add(point);
    _selectedSketchVertexIndex = null;
    _isDraggingSketchVertex = false;
    _updateRealTimeIntersection();
    _notify();
  }

  void handlePivotTap(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.pivot) return;
    if (!_canAcceptSketchInput()) return;

    if (_pivotCenter == null) {
      if (!_ensureDrawingStarted()) return;
      _pivotCenter = point;
      _pivotAdjustUiVisible = false;
      _notify();
      return;
    }

    if (_pivotRadiusFinalized) {
      if (_isTapInsidePivotSketch(point)) {
        _pivotAdjustUiVisible = true;
        _notify();
      }
      return;
    }

    _setPivotPreview(point, finalize: true);
  }

  bool _isTapInsidePivotSketch(LatLng point) {
    final geometry = liveGeometry;
    if (geometry is! DrawingPolygon) return false;
    if (geometry.coordinates.isEmpty) return false;
    return DrawingUtils.isPointInPolygon(point, geometry.coordinates.first);
  }

  void beginPivotHandleDrag() {
    if (_isDisposed) return;
    _isPivotHandleDragging = true;
    _notify();
  }

  void endPivotHandleDrag() {
    if (_isDisposed) return;
    if (!_isPivotHandleDragging) return;
    _isPivotHandleDragging = false;
    _notify();
  }

  /// Move o centro do pivô em sketch.
  ///
  /// Sem raio, só reposiciona o centro. Com raio, preserva [_pivotRadiusMeters]
  /// e recoloca a borda no mesmo azimute.
  void movePivotCenter(LatLng newCenter) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.pivot) return;
    if (!_canAcceptSketchInput()) return;
    if (_pivotCenter == null) return;

    final radius = _pivotRadiusMeters;
    final edge = _pivotPreviewEdge;
    if (edge == null || radius == null || radius <= 0) {
      _pivotCenter = newCenter;
      _notify();
      return;
    }

    final distance = const Distance();
    final bearing = distance.bearing(_pivotCenter!, edge);
    _pivotCenter = newCenter;
    _pivotPreviewEdge = distance.offset(newCenter, radius, bearing);
    _updateRealTimeIntersection();
    _notify();
  }

  void updatePivotEdge(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.pivot) return;
    if (_pivotCenter == null) return;
    if (_stateMachine.currentState != DrawingState.drawing) return;

    _setPivotPreview(point, finalize: false);
  }

  void finalizePivotEdge(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.pivot) return;
    if (_pivotCenter == null) return;
    _setPivotPreview(point, finalize: true);
  }

  void _setPivotPreview(LatLng point, {required bool finalize}) {
    _pivotPreviewEdge = point;
    _pivotRadiusMeters = _distanceMeters(_pivotCenter!, point);
    _updateRealTimeIntersection();

    if (finalize && _pivotRadiusMeters! > 0) {
      _pivotRadiusFinalized = true;
    }

    _notify();
  }

  void beginFreehandStroke(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.freehand) return;
    if (!_canAcceptSketchInput()) return;
    if (!_ensureDrawingStarted()) return;

    _freehandPoints.clear();
    _freehandStrokeActive = true;
    _freehandPoints.add(point);
    _notify();
  }

  void extendFreehandStroke(LatLng point) {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.freehand) return;
    if (!_freehandStrokeActive) return;

    _appendPointWithMinDistance(_freehandPoints, point);
    _notify();
  }

  void endFreehandStroke() {
    if (_isDisposed) return;
    if (_stateMachine.currentTool != DrawingTool.freehand) return;
    if (!_freehandStrokeActive) return;

    _freehandStrokeActive = false;

    if (_freehandPoints.length < 3) {
      _freehandPoints.clear();
      revertToIdleIfDrawingSketchEmpty();
      // O revert limpa _errorMessage ao voltar para idle. A rejeição
      // precisa ficar visível depois disso.
      _errorMessage = 'Traçado muito curto.';
      _notify();
      return;
    }

    _updateRealTimeIntersection();
    _notify();
  }

  bool _canAcceptSketchInput() {
    return _stateMachine.currentState == DrawingState.armed ||
        _stateMachine.currentState == DrawingState.drawing;
  }

  DrawingGeometry? buildSketchLiveGeometry() {
    switch (_stateMachine.currentTool) {
      case DrawingTool.polygon:
        return _buildPolygonLiveGeometry();
      case DrawingTool.freehand:
        return _buildFreehandLiveGeometry();
      case DrawingTool.pivot:
        return _buildPivotLiveGeometry();
      default:
        if (_currentPoints.isNotEmpty) {
          return _buildPolygonLiveGeometry();
        }
        return null;
    }
  }
}
