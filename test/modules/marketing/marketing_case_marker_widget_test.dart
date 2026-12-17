import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_case_marker.dart';

void main() {
  group('MarketingCaseMarker', () {
    test(
      'mantém pin compacto longe e cartão de leitura a partir do zoom 15',
      () {
        expect(MarketingCaseMarker.isReadingZoom(14.9), isFalse);
        expect(MarketingCaseMarker.isReadingZoom(15), isTrue);

        expect(
          MarketingCaseMarker.pinWidth(PlanoMarketing.prata, zoom: 12),
          100,
        );
        const border = 2.5;
        const inner = 100 - 2 * border;
        final portraitHeight =
            inner / MarketingCaseMarker.portraitAspect + 20 + 2 * border;
        final compactHeight = MarketingCaseMarker.pinHeight(
          PlanoMarketing.prata,
          zoom: 12,
        );
        expect(compactHeight, isNot(125));
        expect(compactHeight, portraitHeight);
        expect(
          MarketingCaseMarker.pinHeight(
            PlanoMarketing.prata,
            zoom: 12,
            aspect: MarketingCaseMarker.landscapeAspect,
          ),
          lessThan(compactHeight),
        );
        expect(
          MarketingCaseMarker.frameAspect(null),
          MarketingCaseMarker.portraitAspect,
        );
        expect(
          MarketingCaseMarker.frameAspect(9 / 16),
          MarketingCaseMarker.portraitAspect,
        );
        expect(
          MarketingCaseMarker.frameAspect(2),
          MarketingCaseMarker.landscapeAspect,
        );
        expect(
          MarketingCaseMarker.pinWidth(PlanoMarketing.ouro, zoom: 15),
          MarketingCaseMarker.readingPinWidth,
        );
        expect(
          MarketingCaseMarker.pinWidth(PlanoMarketing.bronze, zoom: 15),
          184,
        );
        expect(
          MarketingCaseMarker.pinHeight(PlanoMarketing.prata, zoom: 15),
          greaterThan(
            MarketingCaseMarker.pinHeight(PlanoMarketing.prata, zoom: 12),
          ),
        );
      },
    );

    test(
      'rememberAspect não redesenha retrato e notifica paisagem uma vez',
      () {
        const urlRetrato = 'https://example.com/pin-aspect-retrato-unico.jpg';
        const urlPaisagem = 'https://example.com/pin-aspect-paisagem-unica.jpg';
        final before = MarketingCaseMarker.aspectRevision.value;

        MarketingCaseMarker.rememberAspect(urlRetrato, 3 / 4);
        expect(MarketingCaseMarker.aspectRevision.value, before);

        MarketingCaseMarker.rememberAspect(urlPaisagem, 4 / 3);
        expect(MarketingCaseMarker.aspectRevision.value, before + 1);

        MarketingCaseMarker.rememberAspect(urlPaisagem, 4 / 3);
        expect(MarketingCaseMarker.aspectRevision.value, before + 1);
      },
    );

    test('case sem metal não usa o piso de zoom do bronze técnico', () {
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.bronze, 10),
        isFalse,
      );
      expect(MarketingCaseMarker.minZoomForTier(PlanoMarketing.bronze), 14.0);
    });

    test('aplica zoom mínimo progressivo por plano', () {
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.ouro, 7.9),
        isFalse,
      );
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.ouro, 8.0),
        isTrue,
      );
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.prata, 11.9),
        isFalse,
      );
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.prata, 12.0),
        isTrue,
      );
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.bronze, 13.9),
        isFalse,
      );
      expect(
        MarketingCaseMarker.isVisibleAtZoom(PlanoMarketing.bronze, 14.0),
        isTrue,
      );
    });

    testWidgets('usa foto depois como imagem principal de Antes/Depois', (
      tester,
    ) async {
      final marketingCase = _case(
        tipo: CaseTipo.antesDepois,
        fotoAntesUrl: 'https://example.com/antes.jpg',
        fotoDepoisUrl: 'https://example.com/depois.jpg',
      );

      await tester.pumpWidget(
        _wrap(MarketingCaseMarker(marketingCase: marketingCase, onTap: () {})),
      );

      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );

      expect(image.imageUrl, 'https://example.com/depois.jpg');
      expect(image.fit, BoxFit.cover);
    });

    testWidgets(
      'usa a foto escolhida no pin quando a avaliação marca o antes',
      (tester) async {
        const antes = 'https://example.com/antes.jpg';
        const depois = 'https://example.com/depois.jpg';
        final marketingCase = _case(
          tipo: CaseTipo.antesDepois,
          fotoAntesUrl: antes,
          fotoDepoisUrl: depois,
          avaliacoesJson: jsonEncode([
            {
              'id': 'cmp-1',
              'titulo': 'Comparação 1',
              'foto_lado_a_path': antes,
              'foto_lado_b_path': depois,
              'foto_pin_url': antes,
            },
          ]),
        );

        await tester.pumpWidget(
          _wrap(
            MarketingCaseMarker(marketingCase: marketingCase, onTap: () {}),
          ),
        );

        final image = tester.widget<CachedNetworkImage>(
          find.byType(CachedNetworkImage),
        );

        expect(image.imageUrl, antes);
      },
    );

    testWidgets('mantem placeholder quando Antes/Depois nao tem fotos', (
      tester,
    ) async {
      final marketingCase = _case(tipo: CaseTipo.antesDepois);

      await tester.pumpWidget(
        _wrap(MarketingCaseMarker(marketingCase: marketingCase, onTap: () {})),
      );

      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byIcon(Icons.agriculture), findsOneWidget);
    });

    testWidgets('mostra badge de ROI calculado para Resultado completo', (
      tester,
    ) async {
      final marketingCase = _case(
        tipo: CaseTipo.resultado,
        fotoPrincipalUrl: 'https://example.com/resultado.jpg',
        prodSemProduto: 60,
        prodComProduto: 64,
        unidadeProdutividade: 'sc/ha',
        custoProdutoPorHa: 90,
        valorGrao: 110,
      );

      await tester.pumpWidget(
        _wrap(MarketingCaseMarker(marketingCase: marketingCase, onTap: () {})),
      );

      expect(find.text('R\$350/ha'), findsOneWidget);
    });

    testWidgets('badge ROI do pin Prata não usa ellipsis (número completo)', (
      tester,
    ) async {
      final marketingCase = _case(
        tipo: CaseTipo.resultado,
        fotoPrincipalUrl: 'https://example.com/resultado.jpg',
        prodSemProduto: 55,
        prodComProduto: 65,
        unidadeProdutividade: 'sc/ha',
        custoProdutoPorHa: 70,
        valorGrao: 105,
      );

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: MarketingCaseMarker.pinWidth(PlanoMarketing.prata),
            height: MarketingCaseMarker.pinHeight(PlanoMarketing.prata) + 10,
            child: MarketingCaseMarker(
              marketingCase: marketingCase,
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 980 = (65-55)*105 - 70 — valor completo, sem prefixo "ROI ".
      expect(find.text('R\$980/ha'), findsOneWidget);

      final roiText = tester.widget<Text>(find.text('R\$980/ha'));
      expect(roiText.overflow, isNot(TextOverflow.ellipsis));
      expect(roiText.softWrap, isFalse);
      expect(roiText.style?.fontSize, 7);

      final produto = tester.widget<Text>(find.text('coach'));
      expect(produto.style?.fontSize, 8);
    });

    testWidgets('zoom 15 aumenta nome e resultado sem ellipsis no valor', (
      tester,
    ) async {
      final marketingCase = _case(
        tipo: CaseTipo.resultado,
        fotoPrincipalUrl: 'https://example.com/resultado.jpg',
        prodSemProduto: 55,
        prodComProduto: 65,
        unidadeProdutividade: 'sc/ha',
        custoProdutoPorHa: 70,
        valorGrao: 105,
      );
      const zoom = 15.0;
      final width = MarketingCaseMarker.pinWidth(
        PlanoMarketing.prata,
        zoom: zoom,
      );
      final height =
          MarketingCaseMarker.pinHeight(PlanoMarketing.prata, zoom: zoom) +
          MarketingCaseMarker.pointerHeight;

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: width,
            height: height,
            child: MarketingCaseMarker(
              marketingCase: marketingCase,
              zoom: zoom,
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('R\$980/ha'), findsOneWidget);
      final roiText = tester.widget<Text>(find.text('R\$980/ha'));
      expect(roiText.style?.fontSize, 14);
      expect(roiText.overflow, isNot(TextOverflow.ellipsis));
      expect(roiText.softWrap, isFalse);

      final produto = tester.widget<Text>(find.text('coach'));
      expect(produto.style?.fontSize, 15);
      expect(produto.maxLines, 1);
      expect(produto.overflow, TextOverflow.ellipsis);

      expect(tester.takeException(), isNull);
    });

    testWidgets('zoom 15 não estoura com textScaleFactor 1.3 do sistema', (
      tester,
    ) async {
      final marketingCase = _case(
        tipo: CaseTipo.resultado,
        fotoPrincipalUrl: 'https://example.com/resultado.jpg',
        prodSemProduto: 55,
        prodComProduto: 65,
        unidadeProdutividade: 'sc/ha',
        custoProdutoPorHa: 70,
        valorGrao: 105,
      );
      const zoom = 15.0;
      final width = MarketingCaseMarker.pinWidth(
        PlanoMarketing.prata,
        zoom: zoom,
      );
      final height =
          MarketingCaseMarker.pinHeight(PlanoMarketing.prata, zoom: zoom) +
          MarketingCaseMarker.pointerHeight;

      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(
        () => tester.platformDispatcher.clearTextScaleFactorTestValue(),
      );

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: width,
            height: height,
            child: MarketingCaseMarker(
              marketingCase: marketingCase,
              zoom: zoom,
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('R\$980/ha'), findsOneWidget);
    });
  });
}

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

MarketingCase _case({
  required CaseTipo tipo,
  String? fotoPrincipalUrl,
  String? fotoAntesUrl,
  String? fotoDepoisUrl,
  String? avaliacoesJson,
  double? prodSemProduto,
  double? prodComProduto,
  String? unidadeProdutividade,
  double? custoProdutoPorHa,
  double? valorGrao,
}) {
  final now = DateTime.utc(2026, 7, 22);
  return MarketingCase(
    id: 'case-1',
    tipo: tipo,
    visibilidade: PlanoMarketing.prata,
    lat: -10,
    lng: -48,
    localizacaoTexto: 'Brejinho',
    produtorFazenda: 'Adriano',
    produtoUtilizado: 'coach',
    dataCase: now,
    fotoPrincipalUrl: fotoPrincipalUrl,
    fotoAntesUrl: fotoAntesUrl,
    fotoDepoisUrl: fotoDepoisUrl,
    avaliacoesJson: avaliacoesJson,
    prodSemProduto: prodSemProduto,
    prodComProduto: prodComProduto,
    unidadeProdutividade: unidadeProdutividade,
    custoProdutoPorHa: custoProdutoPorHa,
    valorGrao: valorGrao,
    criadoEm: now,
    atualizadoEm: now,
  );
}
