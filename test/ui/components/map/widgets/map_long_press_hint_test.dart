import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/components/map/widgets/map_long_press_hint.dart';
import 'package:soloforte_app/ui/screens/map/utils/map_long_press_prefs.dart';

void main() {
  testWidgets('390x844 — mão e legenda, sem Entendi, toque atravessa', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Stack(children: [MapLongPressHint(visible: true)]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.text(kMapLongPressHintMessage), findsOneWidget);
    expect(find.byKey(const Key('map_long_press_hand')), findsOneWidget);
    expect(find.text('Entendi'), findsNothing);

    final ignore = tester.widget<IgnorePointer>(
      find.descendant(
        of: find.byType(MapLongPressHint),
        matching: find.byType(IgnorePointer),
      ),
    );
    expect(ignore.ignoring, isTrue);
    expect(tester.takeException(), isNull);
  });
}
