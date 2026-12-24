import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_colormap.dart';
import 'package:soloforte_app/ui/components/map/map_ndvi_color_legend.dart';

void main() {
  const ndviClasses = NdviColorClass.values;

  Future<void> pumpLegend(
    WidgetTester tester, {
    bool labelsToTheRight = true,
    bool refined = false,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 480,
                height: 160,
                child: MapNdviColorLegend(
                  key: ValueKey('$labelsToTheRight-$spectralIndex'),
                  labelsToTheRight: labelsToTheRight,
                  refined: refined,
                  spectralIndex: spectralIndex,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void expectAllLabels({
    required WidgetTester tester,
    required NdviSpectralIndex spectralIndex,
    required bool visible,
  }) {
    final classes = ndviSpectralColormapClasses(spectralIndex);
    for (final c in classes) {
      final matcher = visible ? findsOneWidget : findsNothing;
      expect(find.text(c.label), matcher, reason: c.label);
      expect(find.text(c.range), matcher, reason: c.range);
    }
    expect(
      find.text(kNdviCloudLegendLabel),
      visible ? findsOneWidget : findsNothing,
    );
    if (visible) {
      expect(
        find.text(ndviSpectralDimensionLabel(spectralIndex)),
        findsOneWidget,
      );
    }
  }

  Color swatchColor(WidgetTester tester, String classKey) {
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byKey(Key('map_ndvi_legend_swatch_$classKey')),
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

    expect(ndviClasses, hasLength(5));
    for (final c in NdviColorClass.values) {
      expect(swatchColor(tester, c.name), Color(c.argb(refined: false)));
    }
    expectAllLabels(
      tester: tester,
      spectralIndex: NdviSpectralIndex.ndvi,
      visible: false,
    );
  });

  testWidgets('imagem Ouro troca só a cor da faixa 0,2 a 0,4', (tester) async {
    await pumpLegend(tester, refined: true);

    for (final c in ndviClasses) {
      final standard = Color(c.argb(refined: false));
      expect(
        swatchColor(tester, c.name),
        c == NdviColorClass.intermediario
            ? const Color(0xFFD9EB59)
            : standard,
        reason: c.name,
      );
    }
  });

  testWidgets('NDVI NDRE NDMI trocam rampa, dimensão e rótulos', (
    tester,
  ) async {
    for (final index in NdviSpectralIndex.values) {
      await pumpLegend(tester, spectralIndex: index);
      final classes = ndviSpectralColormapClasses(index);
      for (final c in classes) {
        expect(
          swatchColor(tester, c.key),
          Color(c.colorArgb(refined: false)),
          reason: '${index.name}.${c.key}',
        );
      }

      await tester.tap(find.byKey(const Key('map_ndvi_legend')));
      await tester.pump();

      expect(
        find.text(ndviSpectralDimensionLabel(index)),
        findsOneWidget,
      );
      expectAllLabels(tester: tester, spectralIndex: index, visible: true);

      await tester.tap(find.byKey(const Key('map_ndvi_legend')));
      await tester.pump();
    }
  });

  testWidgets('aberta mostra nome e faixa na ordem das cores', (
    tester,
  ) async {
    await pumpLegend(tester);
    await tester.tap(find.byKey(const Key('map_ndvi_legend')));
    await tester.pump();

    expectAllLabels(
      tester: tester,
      spectralIndex: NdviSpectralIndex.ndvi,
      visible: true,
    );
    double? previousSwatchTop;
    double? previousLabelTop;
    for (final c in ndviClasses) {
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

    expectAllLabels(
      tester: tester,
      spectralIndex: NdviSpectralIndex.ndvi,
      visible: true,
    );

    await tester.fling(
      find.byKey(const Key('map_ndvi_legend')),
      const Offset(-80, 0),
      800,
    );
    await tester.pump();

    expectAllLabels(
      tester: tester,
      spectralIndex: NdviSpectralIndex.ndvi,
      visible: false,
    );
  });

  testWidgets('os dois lados abrem sem overflow', (tester) async {
    for (final labelsToTheRight in const [false, true]) {
      await pumpLegend(tester, labelsToTheRight: labelsToTheRight);
      await tester.tap(find.byKey(const Key('map_ndvi_legend')));
      await tester.pump();

      expectAllLabels(
        tester: tester,
        spectralIndex: NdviSpectralIndex.ndvi,
        visible: true,
      );
      expect(tester.takeException(), isNull);
    }
  });
}