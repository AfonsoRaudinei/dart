import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/components/premium/premium_segmented_bar.dart';

void main() {
  testWidgets('marca a aba escolhida e só avisa ao trocar', (tester) async {
    final semantics = tester.ensureSemantics();
    final changes = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PremiumSegmentedBar<int>(
            segments: const [
              (value: 1, label: 'Visitas'),
              (value: 2, label: 'Plantios'),
            ],
            selected: 1,
            onChanged: changes.add,
          ),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.text('Visitas')),
      isSemantics(label: 'Visitas', isSelected: true, isButton: true),
    );
    // Alvo de toque confortável.
    expect(tester.getSize(find.byType(PremiumSegmentedBar<int>)).height, 48);

    await tester.tap(find.text('Visitas'));
    await tester.tap(find.text('Plantios'));

    expect(changes, [2]);
    semantics.dispose();
  });
}
