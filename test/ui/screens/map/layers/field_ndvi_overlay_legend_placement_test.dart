import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/ui/screens/map/layers/field_ndvi_overlay_layer.dart';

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

  test('sem chrome a folga extra é zero', () {
    expect(
      fieldNdviLegendChromeClearance(
        tallContextCard: false,
        compactContextCard: false,
        drawingToolbar: false,
      ),
      0,
    );
  });

  test('card de contexto sobe a faixa no mesmo canto esquerdo', () {
    final clearance = fieldNdviLegendChromeClearance(
      tallContextCard: true,
      compactContextCard: false,
      drawingToolbar: false,
    );
    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 0,
      chromeClearance: clearance,
    );

    expect(placement.left, kFieldNdviLegendLeftInset);
    expect(placement.labelsToTheRight, isTrue);
    expect(
      placement.bottom,
      kMapContextCardBottomInset +
          kFieldNdviLegendTallContextCardClearance +
          kFieldNdviLegendChromeGap,
    );
  });

  test('toolbar de desenho sobe a faixa acima da barra inferior', () {
    final clearance = fieldNdviLegendChromeClearance(
      tallContextCard: false,
      compactContextCard: false,
      drawingToolbar: true,
    );
    final placement = pinNdviColorLegendToBottomLeft(
      viewportWidth: viewportWidth,
      safeBottom: 0,
      chromeClearance: clearance,
    );

    expect(
      placement.bottom,
      kDrawingBottomToolbarHeight + kMapContextCardToolbarGap,
    );
  });
}
