import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/design/map_pin_appearance.dart';
import 'package:soloforte_app/core/widgets/map/floating_map_pin.dart';

const _body = Key('body');

Widget _pin({required bool animate, bool reduceMotion = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: MapPinAppearance(
        style: MapPinIconStyle.campo,
        animate: animate,
        child: Center(
          child: SizedBox(
            width: 40,
            height: FloatingMapPin.heightFor(40),
            child: const FloatingMapPin(
              bodyHeight: 40,
              seed: 'a',
              child: ColoredBox(key: _body, color: Colors.red),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('pino sobe e desce quando a animação está ligada', (
    tester,
  ) async {
    await tester.pumpWidget(_pin(animate: true));
    final positions = <double>{};
    for (var i = 0; i < 6; i++) {
      positions.add(tester.getTopLeft(find.byKey(_body)).dy);
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(positions.length, greaterThan(2));
    final spread =
        positions.reduce((a, b) => a > b ? a : b) -
        positions.reduce((a, b) => a < b ? a : b);
    expect(spread, lessThanOrEqualTo(FloatingMapPin.travel));
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('pinos no mesmo ponto sobem juntos, mesmo entrando depois', (
    tester,
  ) async {
    Widget stack({required bool second}) {
      Widget pin(Key key) => SizedBox(
        width: 40,
        height: FloatingMapPin.heightFor(40),
        child: FloatingMapPin(
          bodyHeight: 40,
          seed: 'mesmo ponto',
          child: ColoredBox(key: key, color: Colors.red),
        ),
      );
      return MaterialApp(
        home: MapPinAppearance(
          style: MapPinIconStyle.campo,
          animate: true,
          child: Stack(
            children: [pin(const Key('a')), if (second) pin(const Key('b'))],
          ),
        ),
      );
    }

    await tester.pumpWidget(stack(second: false));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpWidget(stack(second: true));

    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.getTopLeft(find.byKey(const Key('b'))).dy,
        closeTo(tester.getTopLeft(find.byKey(const Key('a'))).dy, 0.01),
      );
    }
  });

  testWidgets('sem a raiz do app o pino fica parado', (tester) async {
    await tester.pumpWidget(_pin(animate: false));
    await tester.pumpAndSettle();

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('respeita Reduzir Movimento', (tester) async {
    await tester.pumpWidget(_pin(animate: true, reduceMotion: true));
    await tester.pumpAndSettle();

    expect(tester.hasRunningAnimations, isFalse);
  });

  test('o alinhamento põe o centro da sombra na coordenada', () {
    const height = 52.0;
    final alignment = FloatingMapPin.alignmentFor(height);
    // flutter_map 7: distância do topo do marcador até o ponto.
    final fromTop = height - 0.5 * height * (alignment.y + 1);

    expect(fromTop, closeTo(height - FloatingMapPin.groundInset, 0.001));
  });
}
