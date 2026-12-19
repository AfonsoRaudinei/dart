import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/avaliacao_item.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/domain/marketing_pin_foto.dart';
import 'package:soloforte_app/modules/marketing/presentation/models/novo_case_comparacao.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/novo_case_antes_depois_section.dart';

void main() {
  const antes = 'https://example.com/antes.jpg';
  const depois = 'https://example.com/depois.jpg';
  const terceira = 'https://example.com/lado-c.jpg';

  group('resolverFotoPinAvaliacao', () {
    test('sem escolha, antes e depois usa o depois', () {
      expect(
        resolverFotoPinAvaliacao(
          escolhida: null,
          fotosPrimeiraPreenchidas: const [antes, depois],
          todas: const [antes, depois],
        ),
        depois,
      );
    });

    test('sem escolha, só antes usa o antes', () {
      expect(
        resolverFotoPinAvaliacao(
          escolhida: null,
          fotosPrimeiraPreenchidas: const [antes],
          todas: const [antes],
        ),
        antes,
      );
    });

    test('escolha do antes permanece com o depois presente', () {
      expect(
        resolverFotoPinAvaliacao(
          escolhida: antes,
          fotosPrimeiraPreenchidas: const [antes, depois],
          todas: const [antes, depois],
        ),
        antes,
      );
    });

    test('escolha removida cai no depois', () {
      expect(
        resolverFotoPinAvaliacao(
          escolhida: 'https://example.com/sumiu.jpg',
          fotosPrimeiraPreenchidas: const [antes, depois],
          todas: const [antes, depois],
        ),
        depois,
      );
    });
  });

  group('fotoPinDoCase', () {
    test('lê foto_pin_url de avaliacoesJson', () {
      final caso = _case(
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

      expect(fotoPinDoCase(caso), antes);
    });

    test('escolhe a foto que só existe no lado C', () {
      final caso = _case(
        fotoAntesUrl: antes,
        fotoDepoisUrl: depois,
        avaliacoesJson: jsonEncode([
          {
            'id': 'cmp-1',
            'titulo': 'Comparação 1',
            'foto_lado_a_path': antes,
            'foto_lado_b_path': depois,
            'foto_lado_c_path': terceira,
            'foto_pin_url': terceira,
          },
        ]),
      );

      expect(fotoPinDoCase(caso), terceira);
    });
  });

  group('AvaliacaoItem foto_pin_url', () {
    test('roundtrip omite quando vazio e preserva quando preenchido', () {
      const semPin = AvaliacaoItem(id: 'av-1', titulo: 'Comparação 1');
      expect(semPin.toJson().containsKey('foto_pin_url'), isFalse);

      final comPin = semPin.copyWith(fotoPinUrl: antes);
      expect(comPin.toJson()['foto_pin_url'], antes);

      final restored = AvaliacaoItem.fromJson(comPin.toJson());
      expect(restored.fotoPinUrl, antes);
      expect(restored.copyWith(clearFotoPinUrl: true).fotoPinUrl, isNull);

      final vazio = AvaliacaoItem.fromJson(const {
        'id': 'av-2',
        'titulo': 'Comparação 1',
        'foto_pin_url': '   ',
      });
      expect(vazio.fotoPinUrl, isNull);
      expect(vazio.toJson().containsKey('foto_pin_url'), isFalse);
    });
  });

  group('carimbarFotoPin', () {
    test('marca só o primeiro item que tem a URL', () {
      final itens = [
        const AvaliacaoItem(
          id: '1',
          titulo: 'Comparação 1',
          fotoLadoAPath: antes,
          fotoLadoBPath: depois,
          fotoPinUrl: 'https://example.com/velha.jpg',
        ),
        const AvaliacaoItem(
          id: '2',
          titulo: 'Comparação 2',
          fotoLadoAPath: antes,
          fotoPinUrl: antes,
        ),
        const AvaliacaoItem(
          id: '3',
          titulo: 'Comparação 3',
          fotoLadoCPath: terceira,
        ),
      ];

      final saida = carimbarFotoPin(itens, antes);

      expect(saida[0].fotoPinUrl, antes);
      expect(saida[1].fotoPinUrl, isNull);
      expect(saida[2].fotoPinUrl, isNull);
      expect(saida[0].toJson().containsKey('foto_pin_url'), isTrue);
      expect(saida[1].toJson().containsKey('foto_pin_url'), isFalse);

      final soNoSegundo = carimbarFotoPin(itens, terceira);
      expect(soNoSegundo[0].fotoPinUrl, isNull);
      expect(soNoSegundo[1].fotoPinUrl, isNull);
      expect(soNoSegundo[2].fotoPinUrl, terceira);

      final sumiu = carimbarFotoPin(itens, 'https://example.com/sumiu.jpg');
      expect(sumiu.every((item) => item.fotoPinUrl == null), isTrue);
    });
  });

  testWidgets('duas fotos sem escolha: pin efetivo é a segunda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? escolhida;
    final conclusaoCtrl = TextEditingController();
    addTearDown(conclusaoCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovoCaseAntesDepoisSection(
            comparacoes: [
              NovoCaseComparacao(
                id: 'cmp-1',
                fotos: [
                  NovoCaseFotoSlot(id: 'slot-a', rotulo: 'Antes', url: antes),
                  NovoCaseFotoSlot(id: 'slot-b', rotulo: 'Depois', url: depois),
                ],
              ),
            ],
            produtoUtilizado: 'Produto',
            hasConclusao: false,
            conclusaoCtrl: conclusaoCtrl,
            onAddComparacao: () {},
            onRemoveComparacao: (_) {},
            onComparacaoChanged: (_, __) {},
            onAddParametro: (_) {},
            onParametroChanged: (_, __) {},
            onDeleteParametro: (_, __) {},
            onSelectParametro: (_, __) {},
            onAddConclusao: () {},
            onRemoveConclusao: () {},
            onFotoPinEscolhida: (url) => escolhida = url,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('No mapa'), findsOneWidget);
    expect(find.text('Usar no mapa'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('foto-pin-selecionada-slot-b')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('foto-pin-slot-a')), findsOneWidget);

    await tester.tap(find.text('Usar no mapa'));
    await tester.pump();

    expect(escolhida, antes);
  });

  test('pin aceita foto escolhida entre as extras', () {
    const item = AvaliacaoItem(
      id: 'a',
      titulo: 'Comparação 1',
      fotoLadoAPath: 'https://f/1.jpg',
      fotosExtras: [(url: 'https://f/4.jpg', legenda: 'Colheita')],
    );
    final carimbado = carimbarFotoPin([item], 'https://f/4.jpg');
    expect(carimbado.single.fotoPinUrl, 'https://f/4.jpg');
    expect(
      fotoPinDoCase(
        _case(
          fotoAntesUrl: 'https://f/1.jpg',
          avaliacoesJson: jsonEncode([carimbado.single.toJson()]),
        ),
      ),
      'https://f/4.jpg',
    );
  });
}

MarketingCase _case({
  String? fotoAntesUrl,
  String? fotoDepoisUrl,
  String? avaliacoesJson,
}) {
  final now = DateTime.utc(2026, 7, 22);
  return MarketingCase(
    id: 'case-1',
    tipo: CaseTipo.antesDepois,
    visibilidade: PlanoMarketing.prata,
    lat: -10,
    lng: -48,
    localizacaoTexto: 'Brejinho',
    produtorFazenda: 'Adriano',
    produtoUtilizado: 'coach',
    fotoAntesUrl: fotoAntesUrl,
    fotoDepoisUrl: fotoDepoisUrl,
    avaliacoesJson: avaliacoesJson,
    criadoEm: now,
    atualizadoEm: now,
  );
}
