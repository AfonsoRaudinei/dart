import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';
import 'package:soloforte_app/ui/components/map/map_ndvi_color_legend.dart';

void main() {
  const classes = NdviColorClass.values;

  Future<void> pumpLegend(
    WidgetTester tester, {
    bool labelsToTheRight = true,
    bool refined = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 480,
              height: 160,
              child: MapNdviColorLegend(
                key: ValueKey(labelsToTheRight),
                labelsToTheRight: labelsToTheRight,
                refined: refined,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void expectAllLabels({required bool visible}) {
    for (final c in classes) {
      final matcher = visible ? findsOneWidget : findsNothing;
      expect(find.text(c.label), matcher, reason: c.label);
      expect(find.text(c.range), matcher, reason: c.range);
    }
    expect(
      find.text(kNdviCloudLegendLabel),
      visible ? findsOneWidget : findsNothing,
    );
  }

  Color swatchColor(WidgetTester tester, NdviColorClass item) {
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byKey(Key('map_ndvi_legend_swatch_${item.name}')),
        matching: find.byType(CustomPaint),
      ),
    );
    // ignore: avoid_dynamic_calls
    return (paint.painter! as dynamic).color as Color;
  }

  testWidgets('recolhida mostra as cinco cores e nenhum rótulo', (
    tester,
  ) async {
    await pumpLegend(tester);

    expect(classes, hasLength(5));
    for (final c in classes) {
      expect(swatchColor(tester, c), Color(c.argb(refined: false)));
    }
    expectAllLabels(visible: false);
  });

  testWidgets('imagem Ouro troca só a cor da faixa 0,2 a 0,4', (tester) async {
    await pumpLegend(tester, refined: true);

    for (final c in classes) {
      final standard = Color(c.argb(refined: false));
      expect(
        swatchColor(tester, c),
        c == NdviColorClass.intermediario
            ? const Color(0xFFD9EB59)
            : standard,
        reason: c.name,
      );
    }
  });

  testWidgets('aberta mostra nome e faixa na ordem das cores', (
    tester,
  ) async {
    await pumpLegend(tester);
    await tester.tap(find.byKey(const Key('map_ndvi_legend')));
    await tester.pump();

    expectAllLabels(visible: true);
    double? previousSwatchTop;
    double? previousLabelTop;
    for (final c in classes) {
      final swatchTop = tester
          .getTopLeft(find.byKey(Key('map_ndvi_legend_swatch_${c.name}')))
          .dy;
      final labelTop = tester.getTopLeft(find.text(c.label)).dy;
      if (previousSwatchTop != null) {
        expect(swatchTop, greaterThan(previousSwatchTop), reason: c.name);
        expect(labelTop, greaterThan(previousLabelTop!), reason: c.label);
      }
      previousSwatchTop = swatchTop;
      previousLabelTop = labelTop;
    }
  });

  testWidgets('arrasto horizontal abre e o segundo gesto recolhe', (
    tester,
  ) async {
    await pumpLegend(tester);

    await tester.fling(
      find.byKey(const Key('map_ndvi_legend')),
      const Offset(80, 0),
      800,
    );
    await tester.pump();

    expectAllLabels(visible: true);

    await tester.fling(
      find.byKey(const Key('map_ndvi_legend')),
      const Offset(-80, 0),
      800,
    );
    await tester.pump();

    expectAllLabels(visible: false);
  });

  testWidgets('os dois lados abrem sem overflow', (tester) async {
    for (final labelsToTheRight in const [false, true]) {
      await pumpLegend(tester, labelsToTheRight: labelsToTheRight);
      await tester.tap(find.byKey(const Key('map_ndvi_legend')));
      await tester.pump();

      expectAllLabels(visible: true);
      expect(tester.takeException(), isNull);
    }
  });
}
