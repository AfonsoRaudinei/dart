import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/screens/map/utils/map_long_press_hint_policy.dart';

void main() {
  final now = DateTime(2026, 12, 18);
  bool show({DateTime? used, DateTime? shown, int count = 0}) =>
      mapLongPressHintShouldShow(
        now: now,
        lastUsed: used,
        lastShown: shown,
        shownCount: count,
      );

  test('usuário novo vê nas primeiras aberturas', () {
    expect(show(), isTrue);
    expect(show(count: 2, shown: now), isTrue);
  });

  test('novo, após aprendizado, só com intervalo de 7 dias', () {
    expect(
      show(count: 3, shown: now.subtract(const Duration(days: 2))),
      isFalse,
    );
    expect(
      show(count: 3, shown: now.subtract(const Duration(days: 8))),
      isTrue,
    );
  });

  test('quem usa recentemente não vê', () {
    expect(show(used: now.subtract(const Duration(days: 3))), isFalse);
  });

  test('quem parou de usar há 14+ dias volta a ver, respeitando intervalo', () {
    final used = now.subtract(const Duration(days: 20));
    expect(show(used: used), isTrue);
    expect(
      show(used: used, shown: now.subtract(const Duration(days: 2))),
      isFalse,
    );
  });
}
