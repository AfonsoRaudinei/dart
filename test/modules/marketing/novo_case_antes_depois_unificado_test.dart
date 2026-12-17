import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

    await tester.scrollUntilVisible(
      find.text('Nome do Talhão (opcional)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Nome do Talhão (opcional)'), findsOneWidget);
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

    final antes = _rotuloComTexto('Antes');
    final depois = _rotuloComTexto('Depois');
    await tester.scrollUntilVisible(
      antes,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(antes, findsOneWidget);
    expect(depois, findsOneWidget);
    expect(find.text('Antes e depois'), findsOneWidget);
    expect(find.text('No mesmo dia'), findsOneWidget);
    expect(find.text('Texto'), findsOneWidget);
    expect(find.byTooltip('Remover foto'), findsNWidgets(2));

    await tester.enterText(antes, 'Concorrente');
    await tester.pumpAndSettle();
    expect(_rotuloComTexto('Concorrente'), findsOneWidget);
    expect(_rotuloComTexto('Antes'), findsNothing);

    await tester.ensureVisible(find.text('No mesmo dia'));
    await tester.tap(find.text('No mesmo dia'));
    await tester.pumpAndSettle();
    expect(_rotuloComTexto('Concorrente'), findsOneWidget);
    expect(_rotuloComTexto('B'), findsOneWidget);
    expect(_rotuloComTexto('Depois'), findsNothing);
    expect(_rotuloComTexto('A'), findsNothing);

    await tester.ensureVisible(find.text('Adicionar foto'));
    await tester.tap(find.text('Adicionar foto'));
    await tester.pumpAndSettle();
    expect(_rotuloComTexto('Concorrente'), findsOneWidget);
    expect(find.byType(FotoPickerWidget), findsNWidgets(3));
    expect(find.text('Adicionar foto'), findsNothing);
    expect(find.byTooltip('Remover foto'), findsNWidgets(3));

    await tester.tap(find.byTooltip('Remover foto').last);
    await tester.pumpAndSettle();
    expect(find.byType(FotoPickerWidget), findsNWidgets(2));
    expect(find.text('Adicionar foto'), findsOneWidget);

    await _preencher(tester, _campoComHint('Produtor *'), 'Fazenda Sul');
    await _preencher(tester, _campoComHint('Produto Utilizado *'), 'Produto X');
    await _preencher(
      tester,
      _campoComHint('Localização (ex: Jataizinho - PR) *'),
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

  test('copyWith e troca de modo preservam data e coordenadas', () {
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

    aplicarModoNasComparacoes(comparacoes, ModoComparativoAvaliacao.mesmoDia);
    expect(comparacoes.first.dataComparacao, data);
    expect(comparacoes.first.latitude, -11);
    expect(comparacoes.first.longitude, -47);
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
      expect(find.text('Usar localização atual'), findsOneWidget);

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
      expect(find.text('Usar localização atual'), findsNWidgets(2));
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
