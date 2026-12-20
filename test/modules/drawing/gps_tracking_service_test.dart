import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/dashboard/domain/location_settings.dart';
import 'package:soloforte_app/modules/drawing/domain/services/gps_tracking_service.dart';

void main() {
  const service = GpsTrackingService();
  const origin = LatLng(-22.0, -47.0);

  group('GpsTrackingService.processPosition', () {
    test('aceita vértice com precisão no teto calibrado (25 m)', () {
      final result = service.processPosition(
        vertices: const [],
        newPoint: origin,
        accuracyM: soloforteGnssMaxWalkVertexAccuracyMeters,
      );
      expect(result.accepted, isTrue);
    });

    test('descarta precisão acima do teto', () {
      final result = service.processPosition(
        vertices: const [],
        newPoint: origin,
        accuracyM: soloforteGnssMaxWalkVertexAccuracyMeters + 1,
      );
      expect(result.accepted, isFalse);
    });

    test('descarta ponto muito próximo do anterior', () {
      const next = LatLng(-22.0, -47.00001);
      final first = service.processPosition(
        vertices: const [],
        newPoint: origin,
        accuracyM: 8,
      );
      expect(first.accepted, isTrue);

      final second = service.processPosition(
        vertices: first.vertices,
        newPoint: next,
        accuracyM: 8,
      );
      expect(second.accepted, isFalse);
    });
  });

  group('classifyAccuracy', () {
    test('excelente abaixo de 8 m', () {
      expect(
        service.classifyAccuracy(soloforteGnssWalkExcellentAccuracyMeters - 0.1),
        GpsQuality.excellent,
      );
    });

    test('aceitável até 25 m', () {
      expect(
        service.classifyAccuracy(soloforteGnssMaxWalkVertexAccuracyMeters),
        GpsQuality.acceptable,
      );
    });

    test('ruim acima de 25 m', () {
      expect(
        service.classifyAccuracy(soloforteGnssMaxWalkVertexAccuracyMeters + 5),
        GpsQuality.poor,
      );
    });
  });
}