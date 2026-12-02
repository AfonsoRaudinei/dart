import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/estoque/data/estoque_repository.dart';
import 'package:soloforte_app/modules/estoque/domain/estoque_item.dart';
import 'package:soloforte_app/modules/estoque/presentation/providers/estoque_providers.dart';
import 'package:soloforte_app/modules/estoque/presentation/screens/estoque_screen.dart';
import 'package:soloforte_app/modules/estoque/presentation/widgets/estoque_item_sheet.dart';

class _Lista extends EstoqueListaNotifier {
  _Lista(this.itens);

  final List<EstoqueItemComSaldo> itens;

  @override
  Future<List<EstoqueItemComSaldo>> build() async => itens;
}

EstoqueItemComSaldo _linha({
  String id = 'item-1',
  String nome = 'Produto de teste',
  double saldo = 2.5,
  DateTime? validade,
  bool comValidade = true,
}) {
  final agora = DateTime(2026, 1, 1);
  return EstoqueItemComSaldo(
    saldo: saldo,
    item: EstoqueItem(
      id: id,
      userId: 'user-1',
      nome: nome,
      tipo: 'Fungicida',
      unidade: 'L',
      validade: comValidade ? (validade ?? DateTime(2020, 3, 5)) : null,
      indicacao: null,
      dose: '2 L/ha',
      valorUnitario: 12.5,
      observacao: null,
      createdAt: agora,
      updatedAt: agora,
      deletedAt: null,
      syncStatus: 'pending_sync',
    ),
  );
}

Future<void> _abrir(
  WidgetTester tester,
  List<EstoqueItemComSaldo> itens,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [estoqueListaProvider.overrideWith(() => _Lista(itens))],
      child: const MaterialApp(home: EstoqueScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _abrirCategoria(WidgetTester tester) async {
  await tester.tap(find.text('Fungicida'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('estoque vazio diz o próximo passo', (tester) async {
    await _abrir(tester, const []);

    expect(find.text('Nada no estoque ainda.'), findsOneWidget);
    expect(find.text('Toque em Adicionar produto.'), findsOneWidget);
    expect(find.text('Adicionar produto'), findsOneWidget);
  });

  testWidgets('cartão mostra saldo brasileiro, vencimento e ações', (
    tester,
  ) async {
    await _abrir(tester, [_linha()]);

    expect(find.text('Produto de teste · 2,50 L · vencido'), findsOneWidget);
    expect(find.text('2 L/ha'), findsNothing);
    expect(find.text('Entrada'), findsNothing);
    await _abrirCategoria(tester);

    expect(find.text('2,50 L'), findsOneWidget);
    expect(find.text('2 L/ha'), findsOneWidget);
    expect(find.text('em estoque'), findsOneWidget);
    expect(find.text('Adicionar produto'), findsNWidgets(2));
    expect(find.text('Vencido em 05/03/2020'), findsOneWidget);
    for (final acao in ['Entrada', 'Saída', 'Editar', 'Remover']) {
      expect(find.text(acao), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('lançamento avisa dentro da própria janela', (tester) async {
    await _abrir(tester, [_linha()]);
    await _abrirCategoria(tester);

    await tester.ensureVisible(find.text('Saída'));
    await tester.tap(find.text('Saída'));
    await tester.pumpAndSettle();

    expect(find.text('Saldo atual: 2,50 L'), findsOneWidget);
    expect(find.text('Lançar saída'), findsOneWidget);

    await tester.ensureVisible(find.text('Lançar saída'));
    await tester.tap(find.text('Lançar saída'));
    await tester.pumpAndSettle();

    expect(find.text('Digite uma quantidade maior que zero.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('valor salvo abre com vírgula e a janela não estoura', (
    tester,
  ) async {
    await _abrir(tester, [_linha()]);
    await _abrirCategoria(tester);

    await tester.ensureVisible(find.text('Editar'));
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('12,5'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(EstoqueItemSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    expect(find.text('12,5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('aviso no fim da janela mantém o Salvar no lugar', (
    tester,
  ) async {
    await _abrir(tester, const []);
    await tester.tap(find.text('Adicionar produto'));
    await tester.pumpAndSettle();
    expect(find.text('Nova categoria'), findsNothing);
    expect(find.text('Novo produto'), findsOneWidget);
    expect(find.text('Mais detalhes'), findsOneWidget);
    expect(find.text('Indicação de uso'), findsNothing);
    await tester.tap(find.text('Mais detalhes'));
    await tester.pumpAndSettle();
    final rolavel = find
        .descendant(
          of: find.byType(EstoqueItemSheet),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Salvar'),
      300,
      scrollable: rolavel,
    );
    final posicao = tester.state<ScrollableState>(rolavel).position;
    posicao.jumpTo(posicao.maxScrollExtent);
    await tester.pumpAndSettle();
    final antes = tester.getRect(find.text('Salvar')).bottom;

    // A validação da tela não toca no banco.
    final campoValor = find.widgetWithText(TextField, 'Valor unitário');
    await tester.enterText(campoValor, '1,2,3');
    await tester.pumpAndSettle();
    posicao.jumpTo(posicao.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Digite o valor com números, como 12,50.'),
      findsOneWidget,
    );
    expect(tester.getRect(find.text('Salvar')).bottom, closeTo(antes, 1));
  });

  testWidgets('linha fechada lista todos e abre o lançamento', (tester) async {
    final itens = [
      for (var i = 0; i < 5; i++)
        _linha(
          id: 'item-$i',
          nome: 'Produto $i',
          saldo: i == 0 ? 0 : 3,
          comValidade: false,
        ),
    ];
    await _abrir(tester, itens);

    expect(find.textContaining('e mais'), findsNothing);
    expect(find.text('Produto 0 · acabou'), findsOneWidget);
    expect(find.text('Produto 4 · 3 L'), findsOneWidget);

    await tester.tap(find.text('Produto 4 · 3 L'));
    await tester.pumpAndSettle();
    expect(find.text('Lançar entrada'), findsOneWidget);
    expect(find.text('Outra data ou nota'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Observação'), findsNothing);

    await tester.tap(find.text('Outra data ou nota'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Data '), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Observação'), findsOneWidget);

    Navigator.of(tester.element(find.text('Lançar entrada'))).pop();
    await tester.pumpAndSettle();
    await _abrirCategoria(tester);
    expect(find.text('acabou'), findsOneWidget);
  });
}
