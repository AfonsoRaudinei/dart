import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_sem_metal_pin.dart';

void main() {
  testWidgets('mostra o troféu preenchendo o pin', (tester) async {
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
    expect(image.fit, BoxFit.contain);
    expect(image.width, MarketingSemMetalPin.size);
    expect(image.height, MarketingSemMetalPin.size);
  });

  testWidgets('toque no troféu dispara o callback', (tester) async {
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