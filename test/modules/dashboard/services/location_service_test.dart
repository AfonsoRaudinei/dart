import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/dashboard/domain/location_settings.dart';
import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';
import 'package:soloforte_app/modules/dashboard/services/location_service.dart';

StreamController<Position> _broadcastPositionHub() =>
    StreamController<Position>.broadcast(sync: true);

PositionStreamFactory _freshBroadcastFactory({
  void Function(LocationSettings settings)? onOpen,
  StreamController<Position>? reuseHub,
}) {
  return (LocationSettings settings) {
    onOpen?.call(settings);
    if (reuseHub != null) return reuseHub.stream;
    return _broadcastPositionHub().stream;
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(LocationService.debugReset);
  tearDown(LocationService.debugReset);

  group('LocationService - Estrutura', () {
    test('deve ser singleton', () {
      final instance1 = LocationService();
      final instance2 = LocationService();

      expect(instance1, equals(instance2));
    });

    test('deve expor stream de localização com precisão GNSS', () {
      final locationService = LocationService();

      expect(locationService.locationStream, isA<Stream<UserLocationFix>>());
    });

    test('stream deve ser broadcast (múltiplos listeners)', () {
      final locationService = LocationService();
      final stream = locationService.locationStream;

      expect(stream.isBroadcast, isTrue);
    });

    test('propaga accuracyM do Position no stream', () async {
      final positions = _broadcastPositionHub();
      LocationService.debugSetPositionStreamFactory(
        _freshBroadcastFactory(reuseHub: positions),
      );

      final locationService = LocationService();
      final fixes = <UserLocationFix>[];
      final sub = locationService.locationStream.listen(fixes.add);
      await Future<void>.delayed(Duration.zero);

      positions.add(
        Position(
          latitude: -10,
          longitude: -48,
          timestamp: DateTime.utc(2026, 7, 6),
          accuracy: 4.2,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(fixes, hasLength(1));
      expect(fixes.single.position, const LatLng(-10, -48));
      expect(fixes.single.accuracyM, 4.2);
      expect(fixes.single.effectiveAccuracyM, 4.2);
      expect(fixes.single.headingDeg, 0);
      expect(fixes.single.timestamp, DateTime.utc(2026, 7, 6));

      await sub.cancel();
      await positions.close();
    });

    test('heading inválido não é propagado no stream', () async {
      final positions = _broadcastPositionHub();
      LocationService.debugSetPositionStreamFactory(
        _freshBroadcastFactory(reuseHub: positions),
      );

      final locationService = LocationService();
      final fixes = <UserLocationFix>[];
      final sub = locationService.locationStream.listen(fixes.add);
      await Future<void>.delayed(Duration.zero);

      positions.add(
        Position(
          latitude: -10,
          longitude: -48,
          timestamp: DateTime.utc(2026, 7, 6),
          accuracy: 4.2,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: -1,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(fixes.single.headingDeg, isNull);
      expect(fixes.single.hasValidHeading, isFalse);

      await sub.cancel();
      await positions.close();
    });

    test('cancela assinatura nativa quando último listener sai', () async {
      var cancelCount = 0;
      final positions = StreamController<Position>.broadcast(
        onCancel: () {
          cancelCount++;
        },
        sync: true,
      );
      LocationService.debugSetPositionStreamFactory(
        _freshBroadcastFactory(reuseHub: positions),
      );

      final locationService = LocationService();
      final stream = locationService.locationStream;
      final first = stream.listen((_) {});
      final second = stream.listen((_) {});
      await Future<void>.delayed(Duration.zero);

      expect(locationService.hasActiveNativeStream, isTrue);

      await first.cancel();
      await Future<void>.delayed(Duration.zero);
      expect(locationService.hasActiveNativeStream, isTrue);
      expect(cancelCount, 0);

      await second.cancel();
      await Future<void>.delayed(Duration.zero);

      expect(locationService.hasActiveNativeStream, isFalse);
      expect(cancelCount, 1);

      await positions.close();
    });

    test('não deve criar múltiplos streams', () {
      final locationService = LocationService();

      final stream1 = locationService.locationStream;
      final stream2 = locationService.locationStream;

      expect(stream1, isA<Stream<UserLocationFix>>());
      expect(stream2, isA<Stream<UserLocationFix>>());
    });

    test('dispose deve executar sem erro', () {
      final locationService = LocationService();
      locationService.locationStream;
      expect(() => locationService.dispose(), returnsNormally);
    });

    test('background cancela assinatura nativa com listeners ativos', () async {
      LocationService.debugSetPositionStreamFactory(_freshBroadcastFactory());

      final locationService = LocationService();
      final sub = locationService.locationStream.listen((_) {});

      await Future<void>.delayed(Duration.zero);
      expect(locationService.hasActiveNativeStream, isTrue);

      locationService.setAppLifecycleForeground(false);
      await Future<void>.delayed(Duration.zero);
      expect(locationService.hasActiveNativeStream, isFalse);

      locationService.setAppLifecycleForeground(true);
      await Future<void>.delayed(Duration.zero);
      expect(locationService.hasActiveNativeStream, isTrue);

      await sub.cancel();
    });

    test('GPS Walk ativo usa perfil de navegação no factory', () async {
      final opened = <LocationSettings>[];
      LocationService.debugSetPositionStreamFactory(
        _freshBroadcastFactory(onOpen: opened.add),
      );

      final locationService = LocationService();
      final sub = locationService.locationStream.listen((_) {});

      await Future<void>.delayed(Duration.zero);
      expect(opened.last, soloforteGnssMapLocationSettings);

      locationService.setGpsWalkNavigationActive(true);
      await Future<void>.delayed(Duration.zero);
      expect(opened.last, soloforteGnssWalkLocationSettings);

      locationService.setGpsWalkNavigationActive(false);
      await Future<void>.delayed(Duration.zero);
      expect(opened.last, soloforteGnssMapLocationSettings);

      await sub.cancel();
    });

    test('pausa do GPS Walk rebaixa para perfil de mapa', () async {
      final opened = <LocationSettings>[];
      LocationService.debugSetPositionStreamFactory(
        _freshBroadcastFactory(onOpen: opened.add),
      );

      final locationService = LocationService();
      final sub = locationService.locationStream.listen((_) {});

      locationService.setGpsWalkNavigationActive(true);
      await Future<void>.delayed(Duration.zero);
      expect(opened.last, soloforteGnssWalkLocationSettings);

      locationService.setGpsWalkPaused(true);
      await Future<void>.delayed(Duration.zero);
      expect(opened.last, soloforteGnssMapLocationSettings);

      locationService.setGpsWalkPaused(false);
      await Future<void>.delayed(Duration.zero);
      expect(opened.last, soloforteGnssWalkLocationSettings);

      await sub.cancel();
    });
  });

  group('resolveCurrentOrLastKnown', () {
    Position sample(double lat) => Position(
      latitude: lat,
      longitude: -48,
      timestamp: DateTime.now(),
      accuracy: 6,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 90,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

    test('usa o fix atual quando o GNSS responde', () async {
      final fix = await resolveCurrentOrLastKnown(
        readCurrent: () async => sample(-15),
        readLastKnown: () async => sample(-1),
      );

      expect(fix?.position, const LatLng(-15, -48));
      expect(fix?.headingDeg, 90);
    });

    test(
      'cai para a última posição quando o fix atual estoura o tempo',
      () async {
        final fix = await resolveCurrentOrLastKnown(
          readCurrent: () => Future<Position>.delayed(
            const Duration(seconds: 2),
            () => sample(-15),
          ),
          readLastKnown: () async => sample(-16),
          timeout: const Duration(milliseconds: 20),
        );

        expect(fix?.position, const LatLng(-16, -48));
      },
    );

    test('retorna null quando não há fix nem última posição', () async {
      final fix = await resolveCurrentOrLastKnown(
        readCurrent: () => Future<Position>.error(TimeoutException('gps')),
        readLastKnown: () async => null,
      );

      expect(fix, isNull);
    });

    test('descarta última posição antiga no fallback geral', () async {
      final fix = await resolveCurrentOrLastKnown(
        readCurrent: () => Future<Position>.error(TimeoutException('gps')),
        readLastKnown: () async => Position(
          latitude: -16,
          longitude: -48,
          timestamp: DateTime.now().subtract(const Duration(hours: 2)),
          accuracy: 20,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
      );

      expect(fix, isNull);
    });

    test('check-in rejeita última posição imprecisa', () async {
      final fix = await resolveCurrentOrLastKnown(
        readCurrent: () => Future<Position>.error(TimeoutException('gps')),
        readLastKnown: () async => Position(
          latitude: -16,
          longitude: -48,
          timestamp: DateTime.now(),
          accuracy: 50,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
        lastKnownPolicy: SoloforteGnssLastKnownPolicy.checkIn,
        trust: GnssFixTrustPolicy.checkIn,
      );

      expect(fix, isNull);
    });

    test('userLocationFixFromPosition rejeita mock no GPS Walk', () {
      final fix = userLocationFixFromPosition(
        Position(
          latitude: -10,
          longitude: -48,
          timestamp: DateTime.utc(2026, 7, 6),
          accuracy: 4,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
          isMocked: true,
        ),
        trust: GnssFixTrustPolicy.gpsWalk,
      );

      expect(fix, isNull);
    });
  });

  group('UserLocationFix', () {
    test('effectiveAccuracyM usa fallback 12m quando accuracy inválida', () {
      const fix = UserLocationFix(position: LatLng(-10, -48), accuracyM: 0);
      expect(fix.effectiveAccuracyM, 12.0);
    });

    test('hasValidHeading reflete rumo GNSS', () {
      const withHeading = UserLocationFix(
        position: LatLng(-10, -48),
        accuracyM: 5,
        headingDeg: 45,
      );
      const withoutHeading = UserLocationFix(
        position: LatLng(-10, -48),
        accuracyM: 5,
      );

      expect(withHeading.hasValidHeading, isTrue);
      expect(withoutHeading.hasValidHeading, isFalse);
    });
  });
}
