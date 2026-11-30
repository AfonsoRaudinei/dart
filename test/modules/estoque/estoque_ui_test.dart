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

EstoqueItemComSaldo _linha() {
  final agora = DateTime(2026, 1, 1);
  return EstoqueItemComSaldo(
    saldo: 2.5,
    item: EstoqueItem(
      id: 'item-1',
      userId: 'user-1',
      nome: 'Produto de teste',
      tipo: 'Fungicida',
      unidade: 'L',
      validade: DateTime(2020, 3, 5),
      indicacao: null,
      dose: null,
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

    expect(find.text('Seu estoque está vazio'), findsOneWidget);
    expect(
      find.text('Toque em Adicionar para criar a primeira categoria.'),
      findsOneWidget,
    );
  });

  testWidgets('cartão mostra saldo brasileiro, vencimento e ações', (
    tester,
  ) async {
    await _abrir(tester, [_linha()]);

    expect(find.text('Produto de teste · 2,50 L'), findsOneWidget);
    expect(find.text('Entrada'), findsNothing);
    await _abrirCategoria(tester);

    expect(find.text('2,50 L'), findsOneWidget);
    expect(find.text('Adicionar produto'), findsOneWidget);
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
    await tester.tap(find.text('Adicionar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Adjuvante');
    await tester.tap(find.text('Continuar'));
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
}
