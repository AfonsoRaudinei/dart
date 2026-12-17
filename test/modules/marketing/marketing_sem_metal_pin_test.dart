import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_case_map_preview_provider.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_sem_metal_pin.dart';

void main() {
  testWidgets('mostra o megafone recortado preenchendo o pin', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MarketingSemMetalPin())),
    );

    expect(find.byType(ClipOval), findsNothing);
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

  testWidgets('toque no megafone dispara o callback', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MarketingSemMetalPin(onTap: () => tapped = true)),
      ),
    );

    await tester.tap(find.byType(MarketingSemMetalPin));
    expect(tapped, isTrue);
  });

  test('limpa a prévia só quando o token ainda é o do sheet', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final tokenA = Object();
    final tokenB = Object();
    final previewA = novoCaseMapPreview(
      token: tokenA,
      lat: -10,
      lng: -48,
      tipo: CaseTipo.resultado,
      metal: null,
      produto: 'coach',
      fotosResultado: const [],
    );
    container.read(marketingCaseMapPreviewProvider.notifier).state = previewA;

    clearMarketingCaseMapPreview(container, tokenB);
    expect(container.read(marketingCaseMapPreviewProvider), previewA);

    clearMarketingCaseMapPreview(container, tokenA);
    expect(container.read(marketingCaseMapPreviewProvider), isNull);
  });

  test(
    'prévia sem metal não marca liberadoEm; com metal usa o pin do metal',
    () {
      final semMetal = novoCaseMapPreview(
        token: Object(),
        lat: -10,
        lng: -48,
        tipo: CaseTipo.resultado,
        metal: null,
        produto: 'coach',
        fotosResultado: const [],
      );
      expect(semMetal.semMetal, isTrue);
      expect(semMetal.pinCase.liberadoEm, isNull);
      expect(semMetal.pinCase.visibilidade, PlanoMarketing.bronze);

      final comMetal = novoCaseMapPreview(
        token: Object(),
        lat: -10,
        lng: -48,
        tipo: CaseTipo.resultado,
        metal: PlanoMarketing.ouro,
        produto: 'coach',
        fotosResultado: const ['https://example.com/foto.jpg'],
      );
      expect(comMetal.semMetal, isFalse);
      expect(comMetal.pinCase.liberadoEm, isNotNull);
      expect(comMetal.pinCase.visibilidade, PlanoMarketing.ouro);
      expect(comMetal.pinCase.fotoPrincipalUrl, 'https://example.com/foto.jpg');
    },
  );

  test('edição sem metal troca o case persistido pela prévia do autor', () {
    final original = MarketingCase(
      id: 'case-1',
      tipo: CaseTipo.resultado,
      visibilidade: PlanoMarketing.prata,
      lat: -10,
      lng: -48,
      localizacaoTexto: 'Local',
      produtorFazenda: 'Fazenda',
      produtoUtilizado: 'Produto',
      liberadoEm: DateTime.utc(2026, 6, 1),
      criadoEm: DateTime.utc(2026, 6, 1),
      atualizadoEm: DateTime.utc(2026, 6, 1),
    );
    final preview = editCaseMapPreview(
      token: Object(),
      caso: original,
      metal: null,
      produto: 'Produto',
      fotosResultado: const [],
    );
    expect(preview.replaceCaseId, 'case-1');
    expect(preview.semMetal, isTrue);
    expect(preview.pinCase.liberadoEm, isNull);
  });
}
