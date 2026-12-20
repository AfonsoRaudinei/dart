import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/dashboard/domain/location_settings.dart';
import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';

Position _samplePosition({
  DateTime? timestamp,
  double accuracy = 8,
  bool isMocked = false,
}) {
  return Position(
    latitude: -15,
    longitude: -48,
    timestamp: timestamp ?? DateTime.utc(2026, 7, 6, 12),
    accuracy: accuracy,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
    isMocked: isMocked,
  );
}

void main() {
  group('isStreamFixAcceptableForCheckInPreview', () {
    test('rejeita fix nulo', () {
      expect(isStreamFixAcceptableForCheckInPreview(null), isFalse);
    });

    test('aceita fix com precisão dentro do limite', () {
      const fix = UserLocationFix(
        position: LatLng(-15, -48),
        accuracyM: 12,
      );
      expect(isStreamFixAcceptableForCheckInPreview(fix), isTrue);
    });

    test('rejeita fix com precisão acima de 30m', () {
      const fix = UserLocationFix(
        position: LatLng(-15, -48),
        accuracyM: 45,
      );
      expect(isStreamFixAcceptableForCheckInPreview(fix), isFalse);
    });
  });

  group('isGnssAccuracyAcceptableForCheckIn', () {
    test('retorna false quando precisão é null', () {
      expect(isGnssAccuracyAcceptableForCheckIn(null), isFalse);
    });

    test('aceita precisão até 30m', () {
      expect(isGnssAccuracyAcceptableForCheckIn(30), isTrue);
      expect(isGnssAccuracyAcceptableForCheckIn(8), isTrue);
    });

    test('rejeita precisão acima de 30m', () {
      expect(isGnssAccuracyAcceptableForCheckIn(31), isFalse);
      expect(isGnssAccuracyAcceptableForCheckIn(120), isFalse);
    });
  });

  group('isLastKnownPositionAcceptableForCheckIn', () {
    final now = DateTime.utc(2026, 7, 6, 12);

    test('rejeita posição antiga', () {
      expect(
        isLastKnownPositionAcceptableForCheckIn(
          timestamp: now.subtract(const Duration(minutes: 6)),
          accuracyMeters: 10,
          now: now,
        ),
        isFalse,
      );
    });

    test('aceita posição recente e precisa', () {
      expect(
        isLastKnownPositionAcceptableForCheckIn(
          timestamp: now.subtract(const Duration(minutes: 2)),
          accuracyMeters: 20,
          now: now,
        ),
        isTrue,
      );
    });

    test('rejeita cache recente mas imprecisa', () {
      expect(
        isLastKnownPositionAcceptableForCheckIn(
          timestamp: now.subtract(const Duration(minutes: 1)),
          accuracyMeters: 45,
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('isLastKnownPositionAcceptable', () {
    final now = DateTime.utc(2026, 7, 6, 12);

    test('aceita fallback geral com limites mais soltos', () {
      expect(
        isLastKnownPositionAcceptable(
          timestamp: now.subtract(const Duration(minutes: 20)),
          accuracyMeters: 80,
          now: now,
        ),
        isTrue,
      );
    });

    test('rejeita precisão muito ruim', () {
      expect(
        isLastKnownPositionAcceptable(
          timestamp: now.subtract(const Duration(minutes: 5)),
          accuracyMeters: 150,
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('isTrustworthyPositionForCheckIn', () {
    test('rejeita mock', () {
      expect(
        isTrustworthyPositionForCheckIn(_samplePosition(isMocked: true)),
        isFalse,
      );
    });

    test('aceita fix real com precisão ok', () {
      expect(isTrustworthyPositionForCheckIn(_samplePosition()), isTrue);
    });
  });

  group('shouldAcceptLiveLocationFix', () {
    test('primeiro fix sempre aceita', () {
      expect(
        shouldAcceptLiveLocationFix(
          lastAcceptedAccuracyM: null,
          nextAccuracyM: 80,
        ),
        isTrue,
      );
    });

    test('aceita fix dentro do limiar de 25m', () {
      expect(
        shouldAcceptLiveLocationFix(
          lastAcceptedAccuracyM: 10,
          nextAccuracyM: 25,
        ),
        isTrue,
      );
    });

    test('rejeita fix claramente pior que o último aceito', () {
      expect(
        shouldAcceptLiveLocationFix(
          lastAcceptedAccuracyM: 12,
          nextAccuracyM: 40,
        ),
        isFalse,
      );
    });

    test('aceita fix acima do limiar se melhorou a precisão', () {
      expect(
        shouldAcceptLiveLocationFix(
          lastAcceptedAccuracyM: 35,
          nextAccuracyM: 30,
        ),
        isTrue,
      );
    });

    test('aceita fix com mesma precisão do último aceito', () {
      expect(
        shouldAcceptLiveLocationFix(
          lastAcceptedAccuracyM: 35,
          nextAccuracyM: 35,
        ),
        isTrue,
      );
    });
  });

  group('GPS Walk vertex accuracy', () {
    test('aceita até 25 m', () {
      expect(isGnssAccuracyAcceptableForGpsWalkVertex(25), isTrue);
      expect(isGnssAccuracyAcceptableForGpsWalkVertex(25.1), isFalse);
    });

    test('rejeita precisão zero ou ausente', () {
      expect(isGnssAccuracyAcceptableForGpsWalkVertex(0), isFalse);
      expect(isGnssAccuracyAcceptableForGpsWalkVertex(null), isFalse);
    });
  });
}