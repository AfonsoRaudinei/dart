import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/components/map/widgets/map_long_press_hand.dart';

void main() {
  testWidgets('mão em 3 momentos do ciclo', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Container(
          color: const Color(0xFF3F7A3F),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final t in [0.0, 0.4, 0.55])
                CustomPaint(
                  size: const Size(200, 200),
                  painter: MapLongPressHandPainter(progress: t),
                ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(Row),
      matchesGoldenFile('goldens/map_long_press_hand.png'),
    );
  });
}
