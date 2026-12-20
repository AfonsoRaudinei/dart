import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';
import 'package:soloforte_app/modules/dashboard/services/location_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../../domain/drawing_state.dart';
import '../../domain/models/drawing_models.dart';
import '../../domain/services/gps_tracking_service.dart';
import '../../domain/services/gps_walk_fix_filter.dart';

/// Orquestra ciclo de vida do GPS tracking no módulo drawing.
///
/// Extraído de [DrawingController] para reduzir acoplamento de estado.
/// Usa o [LocationService] compartilhado (stream único com o mapa/geofence).
class DrawingGpsOrchestrator extends ChangeNotifier {
  DrawingGpsOrchestrator({
    required GpsTrackingService gpsTrackingService,
    LocationService? locationService,
    required bool Function() isDisposed,
    required DrawingState Function() currentState,
    required bool Function() startGpsTrackingState,
    required bool Function() finalizeGpsTrackingState,
    required void Function(String message) setErrorMessage,
    required void Function(DrawingGeometry? geometry) setPreviewGeometry,
    required void Function(DrawingOrigin? origin) setImportOrigin,
    required void Function() notifyHost,
  }) : _gpsTrackingService = gpsTrackingService,
       _locationService = locationService ?? LocationService(),
       _isDisposed = isDisposed,
       _currentState = currentState,
       _startGpsTrackingState = startGpsTrackingState,
       _finalizeGpsTrackingState = finalizeGpsTrackingState,
       _setErrorMessage = setErrorMessage,
       _setPreviewGeometry = setPreviewGeometry,
       _setImportOrigin = setImportOrigin,
       _notifyHost = notifyHost;

  final GpsTrackingService _gpsTrackingService;
  final LocationService _locationService;
  final bool Function() _isDisposed;
  final DrawingState Function() _currentState;
  final bool Function() _startGpsTrackingState;
  final bool Function() _finalizeGpsTrackingState;
  final void Function(String message) _setErrorMessage;
  final void Function(DrawingGeometry? geometry) _setPreviewGeometry;
  final void Function(DrawingOrigin? origin) _setImportOrigin;
  final void Function() _notifyHost;

  List<LatLng> _gpsVertices = [];
  double _gpsLastAccuracyM = 0.0;
  bool _gpsIsPaused = false;
  bool _gpsStoppedOpen = false;
  bool _gpsOriginReview = false;
  StreamSubscription<UserLocationFix>? _gpsSub;
  final GpsWalkFixFilter _gpsWalkFixFilter = GpsWalkFixFilter();

  List<LatLng> get gpsVertices => List.unmodifiable(_gpsVertices);
  double get gpsLastAccuracyM => _gpsLastAccuracyM;
  bool get gpsIsPaused => _gpsIsPaused;
  bool get gpsWarmingUp => _gpsWalkFixFilter.isWarmingUp;

  /// Stream encerrado com os vértices preservados. O anel continua aberto.
  bool get gpsStoppedOpen => _gpsStoppedOpen;
  bool get gpsOriginReview => _gpsOriginReview;

  GpsQuality get gpsAccuracyQuality =>
      _gpsTrackingService.classifyAccuracy(_gpsLastAccuracyM);

  Future<void> startGpsTracking() async {
    if (_isDisposed()) return;

    final permitted = await _locationService.ensureLocationPermission();
    if (!permitted) {
      _setErrorMessage('Permissão de localização negada');
      _notifyHost();
      return;
    }

    await _gpsSub?.cancel();
    _gpsSub = null;

    _gpsVertices = [];
    _gpsLastAccuracyM = 0.0;
    _gpsIsPaused = false;
    _gpsStoppedOpen = false;
    _gpsWalkFixFilter.reset();

    final ok = _startGpsTrackingState();
    if (!ok) {
      AppLogger.debug(
        'GPS: falha ao transicionar para gpsTracking',
        tag: 'DrawingGpsOrchestrator',
      );
      return;
    }

    _locationService.setGpsWalkNavigationActive(true);
    _locationService.setGpsWalkPaused(false);

    _gpsSub = _locationService.locationStream.listen(
      (UserLocationFix fix) {
        if (_isDisposed()) return;
        if (_gpsIsPaused || _gpsStoppedOpen) return;
        if (_currentState() != DrawingState.gpsTracking) {
          _stopWalkNativeProfile();
          _gpsSub?.cancel();
          return;
        }

        final filtered = _gpsWalkFixFilter.process(fix);
        _gpsLastAccuracyM = filtered.lastAccuracyM;
        final smoothed = filtered.point;
        if (smoothed != null) {
          final result = _gpsTrackingService.processPosition(
            vertices: _gpsVertices,
            newPoint: smoothed,
            accuracyM: fix.accuracyM,
          );

          _gpsLastAccuracyM = result.lastAccuracyM ?? _gpsLastAccuracyM;
          if (result.accepted) {
            _gpsVertices = result.vertices;
          }
        }
        _notifyHost();
      },
      onError: (Object error) {
        AppLogger.warning(
          'GPS stream error: $error',
          tag: 'DrawingGpsOrchestrator',
        );
        _setErrorMessage('Erro no GPS: verifique o sinal');
        if (!_isDisposed()) {
          _notifyHost();
        }
      },
      cancelOnError: false,
    );

    _notifyHost();
  }

  void pauseGpsTracking() {
    if (_isDisposed()) return;
    _gpsIsPaused = true;
    _gpsWalkFixFilter.reset();
    _locationService.setGpsWalkPaused(true);
    _notifyHost();
  }

  void resumeGpsTracking() {
    if (_isDisposed()) return;
    _gpsIsPaused = false;
    _gpsWalkFixFilter.reset();
    _locationService.setGpsWalkPaused(false);
    _notifyHost();
  }

  void undoLastGpsVertex() {
    if (_isDisposed()) return;
    _gpsVertices = _gpsTrackingService.undoLastVertex(_gpsVertices);
    _notifyHost();
  }

  void finalizeGpsTracking() {
    if (_isDisposed()) return;

    final polygon = _gpsTrackingService.finalize(_gpsVertices);
    if (polygon == null) {
      _setErrorMessage(
        'Mínimo de $kGpsMinVertices pontos necessários para finalizar',
      );
      _notifyHost();
      return;
    }

    _stopWalkStreamAndProfile();

    _setPreviewGeometry(polygon);
    _setImportOrigin(null);
    _gpsOriginReview = true;

    final ok = _finalizeGpsTrackingState();
    if (!ok) {
      AppLogger.debug(
        'GPS: falha ao transicionar para reviewing',
        tag: 'DrawingGpsOrchestrator',
      );
    }

    _gpsVertices = [];
    _gpsIsPaused = false;
    _gpsStoppedOpen = false;
    _gpsWalkFixFilter.reset();
    _notifyHost();
  }

  /// Encerra o stream GPS e mantém os vértices.
  void stopGpsStreamKeepingVertices() {
    if (_isDisposed()) return;
    if (_currentState() != DrawingState.gpsTracking) return;
    if (_gpsStoppedOpen) return;
    if (_gpsVertices.length < 2) return;

    _stopWalkNativeProfile();
    _gpsSub?.cancel();
    _gpsSub = null;
    _gpsIsPaused = false;
    _gpsStoppedOpen = true;
    _gpsWalkFixFilter.reset();
    _notifyHost();
  }

  void addManualGpsPoint(LatLng point, {required double accuracyM}) {
    if (_isDisposed()) return;
    if (_currentState() != DrawingState.gpsTracking) {
      AppLogger.debug(
        'addManualGpsPoint ignorado — estado não é gpsTracking',
        tag: 'DrawingGpsOrchestrator',
      );
      return;
    }
    if (_gpsStoppedOpen) return;

    final result = _gpsTrackingService.processPosition(
      vertices: _gpsVertices,
      newPoint: point,
      accuracyM: accuracyM,
    );

    _gpsLastAccuracyM = result.lastAccuracyM ?? _gpsLastAccuracyM;
    if (result.accepted) {
      _gpsVertices = result.vertices;
    }
    _notifyHost();
  }

  void cancelTracking() {
    if (_currentState() != DrawingState.gpsTracking) return;
    _stopWalkStreamAndProfile();
    _gpsVertices = [];
    _gpsIsPaused = false;
    _gpsStoppedOpen = false;
    _gpsWalkFixFilter.reset();
  }

  void clearReviewOrigin() {
    _gpsOriginReview = false;
  }

  void _stopWalkNativeProfile() {
    _locationService.setGpsWalkPaused(false);
    _locationService.setGpsWalkNavigationActive(false);
  }

  void _stopWalkStreamAndProfile() {
    _stopWalkNativeProfile();
    _gpsSub?.cancel();
    _gpsSub = null;
  }

  @override
  void dispose() {
    _stopWalkStreamAndProfile();
    super.dispose();
  }
}
