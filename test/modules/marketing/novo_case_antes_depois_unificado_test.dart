import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/comparacao_acoes.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/presentation/models/novo_case_comparacao.dart';
import 'package:soloforte_app/modules/marketing/presentation/screens/novo_case_sheet.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/foto_picker_widget.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/novo_case_antes_depois_section.dart';

import 'fake_teste_execucao_lookup.dart';

void main() {
  testWidgets('Antes/Depois unificado: adicionar e remover comparação extra', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.antesDepois,
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Comparação 1'), findsOneWidget);
    expect(find.text('Adicionar comparação'), findsOneWidget);
    expect(find.text('Adicionar Avaliação'), findsNothing);

    await tester.ensureVisible(find.text('Adicionar comparação'));
    await tester.tap(find.text('Adicionar comparação'));
    await tester.pumpAndSettle();
    expect(find.text('Comparação 2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Comparação 2'), findsNothing);
    expect(find.text('Comparação 1'), findsOneWidget);
  });

  testWidgets('CaseTipo.avaliacao abre fluxo Antes/Depois unificado', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.avaliacao,
              onClose: () {},
              onPublicar: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Avaliação'), findsOneWidget);
    expect(find.text('Antes/Depois'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('PRODUTIVIDADE (OPCIONAL)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(_campoComHint('Valor *'), findsNothing);
    expect(_campoComHint('Valor'), findsOneWidget);

    expect(find.text('Talhão'), findsNothing);
    final detalhes = find.text('Adicionar talhão, área e cultura');
    await tester.ensureVisible(detalhes);
    await tester.tap(detalhes);
    await tester.pumpAndSettle();

    expect(detalhes, findsNothing);
    expect(find.text('Talhão'), findsOneWidget);
    expect(find.text('Cultura'), findsOneWidget);
    expect(find.text('Adicionar comparação'), findsOneWidget);
  });

  testWidgets('Comparação: rótulo editável, até 3 fotos e pelo menos uma', (
    tester,
  ) async {
    MarketingCase? publicado;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
        ],
        child: MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10.0,
              lng: -48.0,
              tipo: CaseTipo.antesDepois,
              onClose: () {},
              onPublicar: (caso) => publicado = caso,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FotoPickerWidget), findsNWidgets(2));
    final pickers = tester.widgetList<FotoPickerWidget>(
      find.byType(FotoPickerWidget),
    );
    expect(pickers.every((picker) => picker.required == false), isTrue);

    final nomes = _campoComHint('Legenda');
    await tester.ensureVisible(nomes.first);
    await tester.pumpAndSettle();
    expect(nomes, findsNWidgets(2));
    expect(_rotuloComTexto('Antes'), findsNothing);
    expect(_rotuloComTexto('Depois'), findsNothing);
    expect(find.text('Antes e depois'), findsNothing);
    expect(find.text('No mesmo dia'), findsNothing);
    expect(find.text('Texto'), findsOneWidget);
    expect(find.byTooltip('Remover foto'), findsNWidgets(2));

    // Quadro vazio: só a câmera, sem texto.
    expect(find.textContaining('Adicionar foto 1'), findsNothing);
    expect(find.text('Câmera ou galeria'), findsNothing);

    final quadro = tester.getRect(find.byType(FotoPickerWidget).first);
    final fechar = tester.getRect(find.byTooltip('Remover foto').first);
    expect(quadro.contains(fechar.center), isTrue);

    // Sem foco no nome, nada de sugestões na tela.
    expect(find.text('Concorrente'), findsNothing);
    await tester.tap(nomes.last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Testemunha'));
    await tester.tap(find.text('Testemunha'));
    await tester.pumpAndSettle();
    expect(_rotuloComTexto('Testemunha'), findsOneWidget);
    expect(find.text('Concorrente'), findsNothing);

    await tester.enterText(nomes.first, 'Concorrente');
    await tester.pumpAndSettle();
    expect(_rotuloComTexto('Concorrente'), findsOneWidget);
    expect(_rotuloComTexto('Testemunha'), findsOneWidget);

    await tester.ensureVisible(find.text('Adicionar foto'));
    await tester.tap(find.text('Adicionar foto'));
    await tester.pumpAndSettle();
    expect(_rotuloComTexto('Concorrente'), findsOneWidget);
    expect(find.byType(FotoPickerWidget), findsNWidgets(3));
    expect(find.byTooltip('Remover foto'), findsNWidgets(3));
    // Sem teto: a 4ª e a 5ª entram do mesmo jeito.
    for (final total in [4, 5]) {
      await tester.ensureVisible(find.text('Adicionar foto'));
      await tester.tap(find.text('Adicionar foto'));
      await tester.pumpAndSettle();
      expect(find.byType(FotoPickerWidget), findsNWidgets(total));
    }
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(find.byTooltip('Remover foto').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remover foto').last);
      await tester.pumpAndSettle();
    }
    expect(find.byType(FotoPickerWidget), findsNWidgets(3));

    await tester.ensureVisible(find.byTooltip('Remover foto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remover foto').last);
    await tester.pumpAndSettle();
    expect(find.byType(FotoPickerWidget), findsNWidgets(2));
    expect(find.text('Adicionar foto'), findsOneWidget);

    await _preencher(
      tester,
      find.widgetWithText(TextFormField, 'Produtor *'),
      'Fazenda Sul',
    );
    await _preencher(
      tester,
      find.widgetWithText(TextFormField, 'Produto utilizado *'),
      'Produto X',
    );
    await _preencher(
      tester,
      find.widgetWithText(TextFormField, 'Localização *'),
      'Jataizinho - PR',
    );
    expect(_campoComHint('Valor *'), findsNothing);
    await tester.ensureVisible(find.text('Deixar no meu mapa'));
    await tester.tap(find.text('Deixar no meu mapa'));
    await tester.pumpAndSettle();

    expect(publicado, isNull);
    expect(
      find.text('Adicione pelo menos uma foto na Comparação 1.'),
      findsOneWidget,
    );
  });

  test('avaliacaoItemDaComparacao repassa data e coordenadas', () {
    final data = DateTime.utc(2026, 5, 20, 8);
    final comparacao = NovoCaseComparacao(
      id: 'cmp-2',
      dataComparacao: data,
      latitude: -10.5,
      longitude: -48.3,
    );

    final item = avaliacaoItemDaComparacao(comparacao, 1, 'Soja');

    expect(item.dataComparacao, data);
    expect(item.latitude, -10.5);
    expect(item.longitude, -48.3);
  });

  test('5 fotos: A/B/C preenchidos e o resto vai para fotosExtras', () {
    final comparacao = NovoCaseComparacao(
      id: 'cmp-5',
      fotos: [
        for (var i = 1; i <= 5; i++)
          NovoCaseFotoSlot(rotulo: 'L$i', url: 'https://f/$i.jpg'),
        NovoCaseFotoSlot(rotulo: 'sem foto'),
      ],
    );

    final item = avaliacaoItemDaComparacao(comparacao, 0, null);

    expect(item.fotoLadoCPath, 'https://f/3.jpg');
    expect(item.fotosExtras, [
      (url: 'https://f/4.jpg', legenda: 'L4'),
      (url: 'https://f/5.jpg', legenda: 'L5'),
    ]);
    expect(item.fotos.map((f) => f.legenda), ['L1', 'L2', 'L3', 'L4', 'L5']);
  });

  test('copyWith preserva data e coordenadas', () {
    final data = DateTime.utc(2026, 6, 2);
    final comparacoes = [
      NovoCaseComparacao(
        id: 'cmp-2',
        dataComparacao: data,
        latitude: -11,
        longitude: -47,
      ),
    ];

    final soFotos = comparacoes.first.copyWith(texto: 'nota');
    expect(soFotos.dataComparacao, data);
    expect(soFotos.latitude, -11);
    expect(soFotos.longitude, -47);
  });

  testWidgets(
    'Comparação 1 sem data própria; Comparação 2 mostra data e localização',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clientLookupProvider.overrideWithValue(_FakeClientLookup()),
            fakeTesteExecucaoLookupOverride,
          ],
          child: MaterialApp(
            home: Scaffold(
              body: NovoCaseSheet(
                lat: -10.0,
                lng: -48.0,
                tipo: CaseTipo.antesDepois,
                onClose: () {},
                onPublicar: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Comparação 1'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Data desta comparação'), findsNothing);
      expect(find.byType(LocalizacaoAtualBotao), findsOneWidget);

      await tester.ensureVisible(find.text('Adicionar comparação'));
      await tester.tap(find.text('Adicionar comparação'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Comparação 2'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Comparação 2'), findsOneWidget);
      expect(find.text('Data desta comparação'), findsOneWidget);
      expect(find.byType(LocalizacaoAtualBotao), findsNWidgets(2));
    },
  );
}

Future<void> _preencher(WidgetTester tester, Finder campo, String valor) async {
  await tester.ensureVisible(campo);
  await tester.enterText(campo, valor);
  await tester.pump();
}

Finder _rotuloComTexto(String texto) {
  return find.byWidgetPredicate(
    (widget) => widget is TextField && widget.controller?.text == texto,
  );
}

Finder _campoComHint(String hint) {
  return find.byWidgetPredicate((widget) {
    return widget is InputDecorator && widget.decoration.hintText == hint;
  });
}

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async => null;

  @override
  Future<List<ClientSummary>> listAtivos() async => const [];
}
