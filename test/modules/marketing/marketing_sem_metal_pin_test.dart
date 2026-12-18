import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_sem_metal_pin.dart';

void main() {
  testWidgets('mostra o ícone vermelho preenchendo o pin de 40 px', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MarketingSemMetalPin())),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect(
      (image.image as AssetImage).assetName,
      MarketingSemMetalPin.assetPath,
    );
    expect(
      MarketingSemMetalPin.assetPath,
      'assets/images/marketing_pin_sem_metal.png',
    );
    expect(MarketingSemMetalPin.size, 40);
    expect(image.fit, BoxFit.contain);
    expect(image.width, MarketingSemMetalPin.size);
    expect(image.height, MarketingSemMetalPin.size);

    final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox));
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(decoration.boxShadow, isNotNull);
    expect(decoration.boxShadow, hasLength(1));
    expect(decoration.boxShadow!.first.blurRadius, 4);
    expect(decoration.boxShadow!.first.offset, const Offset(0, 2));
    expect(
      decoration.boxShadow!.first.color,
      Colors.black.withValues(alpha: 0.28),
    );
  });

  testWidgets('toque no ícone vermelho dispara o callback', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MarketingSemMetalPin(onTap: () => tapped = true)),
      ),
    );

    await tester.tap(find.byType(MarketingSemMetalPin));
    expect(tapped, isTrue);
  });
}
