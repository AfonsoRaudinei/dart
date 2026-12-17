import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/components/map/map_sheet_state.dart';
import 'package:soloforte_app/ui/screens/map/providers/map_armed_mode_provider.dart';
import 'package:soloforte_app/ui/screens/map/utils/map_long_press_hint_scheduler.dart';

void main() {
  group('mapLongPressHintEnvironmentReady', () {
    test('true when map ready and UI idle', () {
      expect(
        mapLongPressHintEnvironmentReady(
          mapReady: true,
          armedMode: ArmedMode.none,
          sheetState: null,
          isModalOpen: false,
          drawingSuppressesTaps: false,
        ),
        isTrue,
      );
    });

    test('false when map not ready', () {
      expect(
        mapLongPressHintEnvironmentReady(
          mapReady: false,
          armedMode: ArmedMode.none,
          sheetState: null,
          isModalOpen: false,
          drawingSuppressesTaps: false,
        ),
        isFalse,
      );
    });

    test('false when modal or sheet open', () {
      expect(
        mapLongPressHintEnvironmentReady(
          mapReady: true,
          armedMode: ArmedMode.none,
          sheetState: null,
          isModalOpen: true,
          drawingSuppressesTaps: false,
        ),
        isFalse,
      );
      expect(
        mapLongPressHintEnvironmentReady(
          mapReady: true,
          armedMode: ArmedMode.none,
          sheetState: const MapSheetState(type: MapSheetType.occurrences),
          isModalOpen: false,
          drawingSuppressesTaps: false,
        ),
        isFalse,
      );
    });

    test('false when armed mode or drawing suppresses taps', () {
      expect(
        mapLongPressHintEnvironmentReady(
          mapReady: true,
          armedMode: ArmedMode.occurrences,
          sheetState: null,
          isModalOpen: false,
          drawingSuppressesTaps: false,
        ),
        isFalse,
      );
      expect(
        mapLongPressHintEnvironmentReady(
          mapReady: true,
          armedMode: ArmedMode.none,
          sheetState: null,
          isModalOpen: false,
          drawingSuppressesTaps: true,
        ),
        isFalse,
      );
    });
  });
}
