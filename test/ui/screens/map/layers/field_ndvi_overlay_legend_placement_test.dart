import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/ui/screens/map/layers/field_ndvi_overlay_layer.dart';
import 'package:soloforte_app/ui/screens/map/providers/map_bottom_left_chrome_height_provider.dart';

void main() {
  const viewportWidth = 400.0;
  const rightReserve = kMapActionColumnRightInset + kMapActionColumnButtonSize;

  test('canto inferior esquerdo usa insets fixos e rótulos à direita', () {
    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 34,
      rightReserve: rightReserve,
    );

    expect(placement.left, kFieldNdviLegendLeftInset);
    expect(placement.bottom, 34 + kMapContextCardBottomInset);
    expect(placement.labelsToTheRight, isTrue);
    expect(
      placement.maxWidth,
      viewportWidth - kFieldNdviLegendLeftInset - rightReserve,
    );
  });

  test('a âncora não depende da posição do raster', () {
    final first = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 0,
      rightReserve: rightReserve,
    );
    final second = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 0,
      rightReserve: rightReserve,
    );

    expect(second.left, first.left);
    expect(second.bottom, first.bottom);
    expect(second.maxWidth, first.maxWidth);
    expect(second.labelsToTheRight, first.labelsToTheRight);
    expect(first.left, kFieldNdviLegendLeftInset);
    expect(first.bottom, kMapContextCardBottomInset);
  });

  test('safe-area diferente só desloca a base', () {
    final flat = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 0,
    );
    final inset = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 21,
    );

    expect(inset.left, flat.left);
    expect(inset.bottom, flat.bottom + 21);
    expect(inset.labelsToTheRight, isTrue);
  });

  test('viewport estreita não deixa largura negativa', () {
    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: 20,
      safeBottom: 0,
      rightReserve: rightReserve,
    );
    expect(placement.maxWidth, 0);
  });

  test('chrome medido sobe a faixa acima da altura real', () {
    const chromeHeight = 188.0;
    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 34,
      measuredChromeHeight: chromeHeight,
    );

    expect(placement.left, kFieldNdviLegendLeftInset);
    expect(placement.labelsToTheRight, isTrue);
    expect(placement.bottom, chromeHeight + kFieldNdviLegendChromeGap);
  });

  testWidgets('reporter republica a altura quando o chrome cresce', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final height = ValueNotifier<double>(48);
    addTearDown(height.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomLeft,
              child: MapBottomLeftChromeHeightReporter(
                child: ValueListenableBuilder<double>(
                  valueListenable: height,
                  builder: (context, value, _) {
                    return SizedBox(width: 120, height: value);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(container.read(mapBottomLeftChromeHeightProvider), 48);

    height.value = 160;
    await tester.pump();
    await tester.pump();

    expect(container.read(mapBottomLeftChromeHeightProvider), 160);
    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 0,
      measuredChromeHeight: container.read(mapBottomLeftChromeHeightProvider),
    );
    expect(placement.bottom, 160 + kFieldNdviLegendChromeGap);
  });
}
