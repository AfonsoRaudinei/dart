import 'package:latlong2/latlong.dart';

import 'package:soloforte_app/modules/dashboard/domain/location_settings.dart';
import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';

/// Resultado de um fix do stream GPS Walk após warm-up, salto e suavização.
class GpsWalkFixFilterResult {
  const GpsWalkFixFilterResult({
    required this.lastAccuracyM,
    required this.warmingUp,
    this.point,
  });

  /// Última precisão recebida — o overlay atualiza mesmo no warm-up.
  final double lastAccuracyM;

  /// `true` enquanto o filtro ainda não liberou o primeiro vértice.
  final bool warmingUp;

  /// Ponto suavizado para [GpsTrackingService.processPosition], ou `null`.
  final LatLng? point;

  bool get shouldEmit => point != null;
}

/// Filtro de fixes do GPS Walk: espera o GNSS firmar, descarta saltos e suaviza.
///
/// [GpsTrackingService] continua só com precisão e segmento mínimo.
/// Ponto manual não passa por este filtro.
class GpsWalkFixFilter {
  GpsWalkFixFilter({DateTime Function()? now}) : _now = now ?? DateTime.now {
    reset();
  }

  final DateTime Function() _now;
  static const Distance _distance = Distance();

  bool _warmingUp = true;
  int _consecutiveGoodFixes = 0;
  DateTime? _warmupStartedAt;
  double _lastAccuracyM = 0;
  LatLng? _lastAcceptedPosition;
  DateTime? _lastAcceptedTimestamp;
  final List<LatLng> _smoothWindow = <LatLng>[];

  bool get isWarmingUp => _warmingUp;

  double get lastAccuracyM => _lastAccuracyM;

  /// Zera warm-up, salto e janela. Chamar em start/pause/resume/cancel/stop/finalize.
  void reset() {
    _warmingUp = true;
    _consecutiveGoodFixes = 0;
    _warmupStartedAt = _now();
    _lastAccuracyM = 0;
    _lastAcceptedPosition = null;
    _lastAcceptedTimestamp = null;
    _smoothWindow.clear();
  }

  GpsWalkFixFilterResult process(UserLocationFix fix) {
    _lastAccuracyM = fix.accuracyM;

    if (!isGnssAccuracyAcceptableForGpsWalkVertex(fix.accuracyM)) {
      _consecutiveGoodFixes = 0;
      return _result();
    }

    if (_isJump(fix)) {
      _consecutiveGoodFixes = 0;
      return _result();
    }

    _rememberAccepted(fix);
    _pushSmooth(fix.position);
    _advanceWarmup(fix.accuracyM);

    if (_warmingUp) {
      return _result();
    }

    return _result(point: _averagedPoint());
  }

  void _advanceWarmup(double accuracyM) {
    if (!_warmingUp) return;

    if (accuracyM <= soloforteGnssWalkWarmupAccuracyMeters) {
      _consecutiveGoodFixes += 1;
    } else {
      _consecutiveGoodFixes = 0;
    }

    if (_consecutiveGoodFixes >= soloforteGnssWalkWarmupGoodFixes) {
      _warmingUp = false;
      return;
    }

    final startedAt = _warmupStartedAt;
    if (startedAt == null) return;
    if (_now().difference(startedAt) >= soloforteGnssWalkWarmupTimeout &&
        isGnssAccuracyAcceptableForGpsWalkVertex(accuracyM)) {
      _warmingUp = false;
    }
  }

  bool _isJump(UserLocationFix fix) {
    final previousPosition = _lastAcceptedPosition;
    final previousTimestamp = _lastAcceptedTimestamp;
    final timestamp = fix.timestamp;
    if (previousPosition == null ||
        previousTimestamp == null ||
        timestamp == null) {
      return false;
    }

    final dtSeconds =
        timestamp.difference(previousTimestamp).inMicroseconds / 1e6;
    if (dtSeconds <= 0) return false;

    final distanceM = _distance.as(
      LengthUnit.Meter,
      previousPosition,
      fix.position,
    );
    return (distanceM / dtSeconds) > soloforteGnssWalkMaxSpeedMps;
  }

  void _rememberAccepted(UserLocationFix fix) {
    _lastAcceptedPosition = fix.position;
    _lastAcceptedTimestamp = fix.timestamp;
  }

  void _pushSmooth(LatLng point) {
    _smoothWindow.add(point);
    if (_smoothWindow.length > soloforteGnssWalkSmoothWindow) {
      _smoothWindow.removeAt(0);
    }
  }

  LatLng _averagedPoint() {
    var lat = 0.0;
    var lng = 0.0;
    for (final point in _smoothWindow) {
      lat += point.latitude;
      lng += point.longitude;
    }
    final n = _smoothWindow.length;
    return LatLng(lat / n, lng / n);
  }

  GpsWalkFixFilterResult _result({LatLng? point}) {
    return GpsWalkFixFilterResult(
      lastAccuracyM: _lastAccuracyM,
      warmingUp: _warmingUp,
      point: point,
    );
  }
}
