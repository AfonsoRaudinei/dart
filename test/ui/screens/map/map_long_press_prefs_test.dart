import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/screens/map/utils/map_long_press_prefs.dart';

void main() {
  test('hint copy is short long-press cue', () {
    expect(kMapLongPressHintMessage, 'Aperte e pressione');
    expect(kMapLongPressOccupiedFeedbackMessage, contains('área livre'));
  });
}