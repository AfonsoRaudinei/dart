import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/permissions/location_permission_gate.dart';
import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';
import 'package:soloforte_app/modules/dashboard/domain/location_settings.dart';

typedef PositionStreamFactory =
    Stream<Position> Function(LocationSettings locationSettings);

/// Política de confiança ao mapear [Position] → [UserLocationFix].
enum GnssFixTrustPolicy {
  /// Aceita qualquer fix reportado pelo SO (mapa, marketing, etc.).
  none,

  /// Check-in de visita — rejeita mock e precisão > 30 m.
  checkIn,

  /// Vértice GPS Walk — rejeita apenas mock.
  gpsWalk,
}

/// Critério para aceitar `getLastKnownPosition` como fallback.
enum SoloforteGnssLastKnownPolicy {
  /// Centralizar mapa e leituras pontuais gerais.
  general,

  /// Check-in de visita (idade + precisão estritas).
  checkIn,
}

bool _isLastKnownAcceptable(
  Position position,
  SoloforteGnssLastKnownPolicy policy,
) {
  switch (policy) {
    case SoloforteGnssLastKnownPolicy.checkIn:
      return isLastKnownPositionAcceptableForCheckIn(
        timestamp: position.timestamp,
        accuracyMeters: position.accuracy,
      );
    case SoloforteGnssLastKnownPolicy.general:
      return isLastKnownPositionAcceptable(
        timestamp: position.timestamp,
        accuracyMeters: position.accuracy,
      );
  }
}

/// Fix atual, ou a última posição conhecida quando o GNSS demora (offline).
@visibleForTesting
Future<UserLocationFix?> resolveCurrentOrLastKnown({
  required Future<Position> Function() readCurrent,
  required Future<Position?> Function() readLastKnown,
  Duration timeout = const Duration(seconds: 10),
  SoloforteGnssLastKnownPolicy lastKnownPolicy =
      SoloforteGnssLastKnownPolicy.general,
  GnssFixTrustPolicy trust = GnssFixTrustPolicy.none,
}) async {
  try {
    final position = await readCurrent().timeout(timeout);
    return userLocationFixFromPosition(position, trust: trust);
  } catch (_) {
    try {
      final last = await readLastKnown();
      if (last == null) return null;
      if (!_isLastKnownAcceptable(last, lastKnownPolicy)) return null;
      return userLocationFixFromPosition(last, trust: trust);
    } catch (_) {
      return null;
    }
  }
}

@visibleForTesting
UserLocationFix? userLocationFixFromPosition(
  Position? position, {
  GnssFixTrustPolicy trust = GnssFixTrustPolicy.none,
}) {
  if (position == null) return null;
  switch (trust) {
    case GnssFixTrustPolicy.none:
      break;
    case GnssFixTrustPolicy.checkIn:
      if (!isTrustworthyPositionForCheckIn(position)) return null;
    case GnssFixTrustPolicy.gpsWalk:
      if (!isTrustworthyPositionForGpsWalk(position)) return null;
  }
  return UserLocationFix(
    position: LatLng(position.latitude, position.longitude),
    accuracyM: position.accuracy,
    headingDeg: position.heading >= 0 ? position.heading : null,
    timestamp: position.timestamp,
  );
}

/// Stream GNSS único do app — perfil e assinatura nativa conforme lifecycle e GPS Walk.
///
/// - Mapa / geofence: [soloforteGnssMapLocationSettings]
/// - GPS Walk ativo e não pausado: [soloforteGnssWalkLocationSettings]
/// - Background: assinatura nativa cancelada (sem fixes até retomar)
class LocationService {
  static LocationService? _instance;
  static PositionStreamFactory _positionStreamFactory = (locationSettings) =>
      Geolocator.getPositionStream(locationSettings: locationSettings);

  StreamController<UserLocationFix>? _controller;
  StreamSubscription<Position>? _subscription;
  LocationSettings? _activeNativeSettings;

  bool _appInForeground = true;
  bool _gpsWalkNavigationActive = false;
  bool _gpsWalkPaused = false;

  @visibleForTesting
  static final List<LocationSettings> debugNativeSettingsOpened = [];

  factory LocationService() {
    _instance ??= LocationService._();
    return _instance!;
  }

  LocationService._();

  bool get _hasStreamListeners => _controller?.hasListener ?? false;

  Stream<UserLocationFix> get locationStream {
    if (_controller == null || _controller!.isClosed) {
      _controller = StreamController<UserLocationFix>.broadcast(
        onListen: () => unawaited(_syncNativeStream()),
        onCancel: () => unawaited(_onBroadcastLastListenerCanceled()),
      );
    }
    return _controller!.stream;
  }

  /// App em primeiro plano (`resumed`) vs background (`inactive`/`paused`/`hidden`).
  void setAppLifecycleForeground(bool inForeground) {
    if (_appInForeground == inForeground) return;
    _appInForeground = inForeground;
    unawaited(_syncNativeStream());
  }

  /// GPS Walk coletando vértices — ativa perfil de navegação no stream compartilhado.
  void setGpsWalkNavigationActive(bool active) {
    if (_gpsWalkNavigationActive == active) return;
    _gpsWalkNavigationActive = active;
    if (!active) {
      _gpsWalkPaused = false;
    }
    unawaited(_syncNativeStream());
  }

  /// Pausa do GPS Walk — rebaixa para perfil de mapa (para updates nativos de nav).
  void setGpsWalkPaused(bool paused) {
    if (!_gpsWalkNavigationActive) return;
    if (_gpsWalkPaused == paused) return;
    _gpsWalkPaused = paused;
    unawaited(_syncNativeStream());
  }

  LocationSettings _effectiveNativeSettings() {
    if (_gpsWalkNavigationActive && !_gpsWalkPaused) {
      return soloforteGnssWalkLocationSettings;
    }
    return soloforteGnssMapLocationSettings;
  }

  bool _shouldRunNativeStream() {
    return _appInForeground && _hasStreamListeners;
  }

  Future<void> _syncNativeStream() async {
    if (!_shouldRunNativeStream()) {
      await _cancelNativeSubscriptionOnly();
      return;
    }

    final desired = _effectiveNativeSettings();
    if (_subscription != null && _activeNativeSettings == desired) {
      return;
    }

    await _cancelNativeSubscriptionOnly();
    _activeNativeSettings = desired;
    debugNativeSettingsOpened.add(desired);

    _subscription = _positionStreamFactory(desired).listen(
      (Position position) {
        if (_gpsWalkNavigationActive &&
            !_gpsWalkPaused &&
            !isTrustworthyPositionForGpsWalk(position)) {
          return;
        }
        final fix = userLocationFixFromPosition(position);
        if (fix == null) return;
        final controller = _controller;
        if (controller != null && !controller.isClosed) {
          controller.add(fix);
        }
      },
      onError: (Object error) {
        final controller = _controller;
        if (controller != null && !controller.isClosed) {
          controller.addError(error);
        }
      },
      cancelOnError: false,
    );
  }

  Future<void> _cancelNativeSubscriptionOnly() async {
    _activeNativeSettings = null;
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  Future<void> _onBroadcastLastListenerCanceled() async {
    await _stopListening();
  }

  Future<void> _stopListening() async {
    await _cancelNativeSubscriptionOnly();

    final controller = _controller;
    _controller = null;

    if (controller != null && !controller.isClosed) {
      await controller.close();
    }
  }

  /// Permissão de localização via Geolocator + [LocationPermissionGate] (sem checar GPS ligado).
  Future<bool> ensureLocationPermission() async {
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await LocationPermissionGate.request();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  Future<bool> checkAvailability() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;
    return ensureLocationPermission();
  }

  static const Duration _pointReadTimeout = Duration(seconds: 10);

  Future<UserLocationFix?> getCurrentPosition() async {
    return resolveCurrentOrLastKnown(
      readCurrent: () => Geolocator.getCurrentPosition(
        locationSettings: soloforteGnssLocationSettingsWithTimeout(
          _pointReadTimeout,
        ),
      ),
      readLastKnown: Geolocator.getLastKnownPosition,
      timeout: _pointReadTimeout,
    );
  }

  /// Leitura pontual para vértice manual do GPS Walk (sem fallback de cache).
  Future<UserLocationFix?> getCurrentPositionForGpsWalk() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: soloforteGnssLocationSettingsWithTimeout(
          _pointReadTimeout,
        ),
      ).timeout(_pointReadTimeout);
      return userLocationFixFromPosition(
        position,
        trust: GnssFixTrustPolicy.gpsWalk,
      );
    } catch (_) {
      return null;
    }
  }

  /// Fix para check-in: preferência pelo GNSS ao vivo; cache só se recente e ≤30 m.
  Future<UserLocationFix?> getCurrentPositionForCheckIn() async {
    return resolveCurrentOrLastKnown(
      readCurrent: () => Geolocator.getCurrentPosition(
        locationSettings: soloforteGnssLocationSettingsWithTimeout(
          _pointReadTimeout,
        ),
      ),
      readLastKnown: Geolocator.getLastKnownPosition,
      timeout: _pointReadTimeout,
      lastKnownPolicy: SoloforteGnssLastKnownPolicy.checkIn,
      trust: GnssFixTrustPolicy.checkIn,
    );
  }

  /// Fix para check-in: preferência pelo GNSS ao vivo; cache só se recente e ≤30 m.
  Future<UserLocationFix?> getCurrentPositionForCheckIn() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: soloforteGnssLocationSettings,
      ).timeout(const Duration(seconds: 10));
      return userLocationFixFromPosition(position);
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) return null;
      if (!isLastKnownPositionAcceptableForCheckIn(
        timestamp: last.timestamp,
        accuracyMeters: last.accuracy,
      )) {
        return null;
      }
      return userLocationFixFromPosition(last);
    }
  }

  void dispose() {
    unawaited(_stopListening());
  }

  @visibleForTesting
  bool get hasActiveNativeStream => _subscription != null;

  @visibleForTesting
  LocationSettings? get debugActiveNativeSettings => _activeNativeSettings;

  @visibleForTesting
  static void debugSetPositionStreamFactory(PositionStreamFactory factory) {
    _positionStreamFactory = factory;
  }

  @visibleForTesting
  static void debugReset() {
    _positionStreamFactory = (locationSettings) =>
        Geolocator.getPositionStream(locationSettings: locationSettings);
    debugNativeSettingsOpened.clear();
    _instance?.dispose();
    _instance = null;
  }
}
