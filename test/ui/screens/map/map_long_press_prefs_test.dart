import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/screens/map/utils/map_long_press_prefs.dart';

void main() {
  test('hint copy references free map area and occurrence', () {
    expect(kMapLongPressHintMessage, contains('área livre'));
    expect(kMapLongPressHintMessage, contains('ocorrência'));
    expect(kMapLongPressHintMessage, contains('Toque e segure'));
    expect(kMapLongPressOccupiedFeedbackMessage, contains('área livre'));
  });
}
