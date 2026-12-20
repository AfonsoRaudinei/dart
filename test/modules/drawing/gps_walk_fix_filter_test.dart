import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/dashboard/domain/location_settings.dart';
import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';
import 'package:soloforte_app/modules/drawing/domain/services/gps_walk_fix_filter.dart';

void main() {
  const origin = LatLng(-22.0, -47.0);
  final t0 = DateTime.utc(2026, 12, 20, 12);

  UserLocationFix fix({
    required LatLng position,
    required double accuracyM,
    DateTime? timestamp,
  }) {
    return UserLocationFix(
      position: position,
      accuracyM: accuracyM,
      timestamp: timestamp,
    );
  }

  GpsWalkFixFilter unlockedFilter({DateTime Function()? now}) {
    final filter = GpsWalkFixFilter(now: now ?? () => t0);
    filter.reset();
    for (var i = 0; i < soloforteGnssWalkWarmupGoodFixes; i++) {
      filter.process(
        fix(
          position: origin,
          accuracyM: 8,
          timestamp: t0.add(Duration(seconds: i)),
        ),
      );
    }
    expect(filter.isWarmingUp, isFalse);
    return filter;
  }

  group('GpsWalkFixFilter warm-up', () {
    test('segura vértices até 3 fixes consecutivos ≤ 12 m', () {
      final filter = GpsWalkFixFilter(now: () => t0)..reset();

      final first = filter.process(
        fix(position: origin, accuracyM: 8, timestamp: t0),
      );
      expect(first.warmingUp, isTrue);
      expect(first.shouldEmit, isFalse);
      expect(first.lastAccuracyM, 8);

      final second = filter.process(
        fix(
          position: origin,
          accuracyM: 10,
          timestamp: t0.add(const Duration(seconds: 1)),
        ),
      );
      expect(second.shouldEmit, isFalse);

      final third = filter.process(
        fix(
          position: origin,
          accuracyM: 12,
          timestamp: t0.add(const Duration(seconds: 2)),
        ),
      );
      expect(third.warmingUp, isFalse);
      expect(third.shouldEmit, isTrue);
    });

    test('timeout de 8 s libera se o último fix ainda cabe em 25 m', () {
      var now = t0;
      final filter = GpsWalkFixFilter(now: () => now)..reset();

      final early = filter.process(
        fix(position: origin, accuracyM: 20, timestamp: t0),
      );
      expect(early.warmingUp, isTrue);
      expect(early.shouldEmit, isFalse);
      expect(early.lastAccuracyM, 20);

      now = t0.add(soloforteGnssWalkWarmupTimeout);
      final afterTimeout = filter.process(
        fix(
          position: origin,
          accuracyM: 20,
          timestamp: t0.add(soloforteGnssWalkWarmupTimeout),
        ),
      );
      expect(afterTimeout.warmingUp, isFalse);
      expect(afterTimeout.shouldEmit, isTrue);
    });

    test('atualiza precisão no overlay durante o warm-up', () {
      final filter = GpsWalkFixFilter(now: () => t0)..reset();
      final result = filter.process(
        fix(position: origin, accuracyM: 18, timestamp: t0),
      );
      expect(result.lastAccuracyM, 18);
      expect(result.shouldEmit, isFalse);
    });
  });

  group('GpsWalkFixFilter jump', () {
    test('descarta salto acima de 4 m/s', () {
      final filter = unlockedFilter();
      const jumped = LatLng(-22.001, -47.0); // ~111 m

      final result = filter.process(
        fix(
          position: jumped,
          accuracyM: 8,
          timestamp: t0.add(const Duration(seconds: 3)),
        ),
      );
      expect(result.shouldEmit, isFalse);
    });

    test('sem timestamp não congela a coleta', () {
      final filter = unlockedFilter();
      const next = LatLng(-22.0001, -47.0);

      final result = filter.process(fix(position: next, accuracyM: 8));
      expect(result.shouldEmit, isTrue);
    });

    test('dt zero não congela a coleta', () {
      final filter = unlockedFilter();
      const next = LatLng(-22.0001, -47.0);
      final sameInstant = t0.add(const Duration(seconds: 2));

      final result = filter.process(
        fix(position: next, accuracyM: 8, timestamp: sameInstant),
      );
      expect(result.shouldEmit, isTrue);
    });
  });

  group('GpsWalkFixFilter smooth', () {
    test('emite a média móvel de lat/lng da janela', () {
      var now = t0;
      final filter = GpsWalkFixFilter(now: () => now)..reset();

      filter.process(fix(position: origin, accuracyM: 20, timestamp: t0));
      now = t0.add(soloforteGnssWalkWarmupTimeout);

      const a = LatLng(-22.0000, -47.0000);
      const b = LatLng(-22.0002, -47.0000);
      const c = LatLng(-22.0004, -47.0000);

      filter.process(
        fix(
          position: a,
          accuracyM: 20,
          timestamp: t0.add(soloforteGnssWalkWarmupTimeout),
        ),
      );
      filter.process(
        fix(
          position: b,
          accuracyM: 8,
          timestamp: t0.add(
            soloforteGnssWalkWarmupTimeout + const Duration(seconds: 10),
          ),
        ),
      );
      final third = filter.process(
        fix(
          position: c,
          accuracyM: 8,
          timestamp: t0.add(
            soloforteGnssWalkWarmupTimeout + const Duration(seconds: 20),
          ),
        ),
      );

      expect(third.shouldEmit, isTrue);
      expect(third.point!.latitude, closeTo(-22.0002, 1e-9));
      expect(third.point!.longitude, closeTo(-47.0000, 1e-9));
    });

    test('pause/reset zera a janela de suavização', () {
      var now = t0;
      final filter = GpsWalkFixFilter(now: () => now)..reset();

      filter.process(fix(position: origin, accuracyM: 20, timestamp: t0));
      now = t0.add(soloforteGnssWalkWarmupTimeout);
      filter.process(
        fix(
          position: const LatLng(-22.0004, -47.0),
          accuracyM: 20,
          timestamp: t0.add(soloforteGnssWalkWarmupTimeout),
        ),
      );

      filter.reset();
      now = t0.add(const Duration(seconds: 30));
      filter.process(fix(position: origin, accuracyM: 8, timestamp: now));
      filter.process(
        fix(
          position: origin,
          accuracyM: 8,
          timestamp: now.add(const Duration(seconds: 1)),
        ),
      );
      final afterReset = filter.process(
        fix(
          position: origin,
          accuracyM: 8,
          timestamp: now.add(const Duration(seconds: 2)),
        ),
      );

      expect(afterReset.shouldEmit, isTrue);
      expect(afterReset.point!.latitude, closeTo(origin.latitude, 1e-9));
      expect(afterReset.point!.longitude, closeTo(origin.longitude, 1e-9));
    });
  });
}
