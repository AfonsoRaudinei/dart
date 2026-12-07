import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/produtividade_unidade.dart';
import 'package:soloforte_app/modules/marketing/domain/story_linhas_publicacao.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/edit_case_sanitize.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/novo_case_resultado_section.dart';

void main() {
  group('StoryLinhasPublicacao.parse', () {
    test('null, vazio, inválido e chave ausente ligam a linha', () {
      for (final raw in <Object?>[null, '', '   ', '{', 'nao-json', '[]', 1]) {
        final linhas = StoryLinhasPublicacao.parse(raw);
        expect(linhas, StoryLinhasPublicacao.todas, reason: '$raw');
      }

      final soGanho = StoryLinhasPublicacao.parse('{"ganho":false}');
      expect(soGanho.ganho, isFalse);
      expect(soGanho.produto, isTrue);
      expect(soGanho.dePara, isTrue);
      expect(soGanho.retorno, isTrue);
      expect(soGanho.marca, isTrue);
    });

    test('só false explícito desliga e true explícito não entra no JSON', () {
      final linhas = StoryLinhasPublicacao.parse(
        '{"produto":true,"ganho":false}',
      );
      expect(linhas.produto, isTrue);
      expect(linhas.ganho, isFalse);
      expect(linhas.toJsonString(), '{"ganho":false}');
    });

    test('toJsonString de todas ligadas é null', () {
      expect(StoryLinhasPublicacao.todas.toJsonString(), isNull);
      expect(
        const StoryLinhasPublicacao(
          produto: false,
          ganho: false,
          dePara: false,
          retorno: false,
          marca: false,
        ).toJsonString(),
        '{"produto":false,"ganho":false,"de_para":false,"retorno":false,"marca":false}',
      );
    });
  });

  test('roundtrip do MarketingCase', () {
    final now = DateTime.utc(2026, 12, 7);
    final base = MarketingCase(
      id: 'case-story',
      tipo: CaseTipo.resultado,
      visibilidade: PlanoMarketing.ouro,
      lat: -11,
      lng: -55,
      localizacaoTexto: 'Sorriso/MT',
      produtorFazenda: 'Fazenda Norte',
      produtoUtilizado: 'FertMax',
      criadoEm: now,
      atualizadoEm: now,
    );

    expect(base.toJson().containsKey('story_linhas_json'), isTrue);
    expect(base.toJson()['story_linhas_json'], isNull);
    expect(
      MarketingCase.fromJson(base.toJson()).storyLinhas,
      StoryLinhasPublicacao.todas,
    );

    final semCampo = Map<String, dynamic>.from(base.toJson())
      ..remove('story_linhas_json');
    expect(
      MarketingCase.fromJson(semCampo).storyLinhas,
      StoryLinhasPublicacao.todas,
    );

    final parcial = base.copyWith(
      storyLinhas: const StoryLinhasPublicacao(ganho: false, retorno: false),
    );
    expect(parcial.copyWith().storyLinhas.ganho, isFalse);

    final json = parcial.toJson();
    expect(jsonDecode(json['story_linhas_json'] as String), {
      'ganho': false,
      'retorno': false,
    });
    final restored = MarketingCase.fromJson(json);
    expect(restored.storyLinhas.ganho, isFalse);
    expect(restored.storyLinhas.retorno, isFalse);
    expect(restored.storyLinhas.produto, isTrue);
    expect(restored.storyLinhas.dePara, isTrue);
    expect(restored.storyLinhas.marca, isTrue);
    expect(restored.produtoUtilizado, 'FertMax');
  });

  test('sanitize zera fora do Resultado e mantém no Resultado', () {
    final now = DateTime.utc(2026, 12, 7);
    MarketingCase base(CaseTipo tipo) => MarketingCase(
      id: 'case-sanitize',
      tipo: tipo,
      visibilidade: PlanoMarketing.prata,
      lat: 0,
      lng: 0,
      localizacaoTexto: 'Sorriso/MT',
      produtorFazenda: 'Fazenda',
      produtoUtilizado: 'FertMax',
      criadoEm: now,
      atualizadoEm: now,
      storyLinhas: const StoryLinhasPublicacao(ganho: false),
    );

    final resultado = sanitizeCaseParaTipo(base(CaseTipo.resultado));
    expect(resultado.storyLinhas.ganho, isFalse);
    expect(resultado.toJson()['story_linhas_json'], '{"ganho":false}');

    final antes = sanitizeCaseParaTipo(base(CaseTipo.antesDepois));
    expect(antes.storyLinhas, StoryLinhasPublicacao.todas);
    expect(antes.toJson()['story_linhas_json'], isNull);

    final avaliacao = sanitizeCaseParaTipo(base(CaseTipo.avaliacao));
    expect(avaliacao.storyLinhas, StoryLinhasPublicacao.todas);
    expect(avaliacao.toJson()['story_linhas_json'], isNull);
  });

  testWidgets('seção Na publicação mostra as cinco linhas', (tester) async {
    final sem = TextEditingController();
    final com = TextEditingController();
    final custo = TextEditingController();
    final grao = TextEditingController();
    addTearDown(() {
      sem.dispose();
      com.dispose();
      custo.dispose();
      grao.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: NovoCaseResultadoSection(
              fotosResultado: const [],
              onFotosChanged: (_) {},
              prodSemProdutoCtrl: sem,
              prodComProdutoCtrl: com,
              custoProdutoPorHaCtrl: custo,
              valorGraoCtrl: grao,
              unidade: ProdutividadeUnidade.scHa,
              tamanhoHa: null,
              areaTotal: null,
              onUnidadeChanged: (_) {},
              onRoiChanged: () {},
              storyLinhas: StoryLinhasPublicacao.todas,
              onStoryLinhasChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(
      find.text('A foto entra sempre. Desligue o que não quer na imagem.'),
      findsOneWidget,
    );
    expect(find.text('Produto'), findsOneWidget);
    expect(find.text('Ganho por hectare'), findsOneWidget);
    expect(find.text('De quanto para quanto'), findsOneWidget);
    expect(find.text('Retorno'), findsOneWidget);
    expect(find.text('Marca, cidade e safra'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(5));
  });
}
