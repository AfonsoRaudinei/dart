import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_tipo_produto.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/categoria_global.dart';
import 'package:soloforte_app/modules/carteira/presentation/providers/carteira_providers.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/categoria_form_dialog.dart';

CategoriaFormResult? lastCategoriaFormSaveResult;

void main() {
  const userId = 'user-categoria-form';

  final tipoPadrao = CarteiraTipoProduto(
    id: 'tipo-1',
    userId: userId,
    codigo: 'rs_ha',
    label: r'R$/ha',
    converteSacasHa: true,
    sistema: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  Future<void> pumpDialog(
    WidgetTester tester, {
    double? initialValorReal,
    String? initialNome,
    String title = 'Nova categoria',
    bool viaSheet = false,
  }) async {
    lastCategoriaFormSaveResult = null;
    final dialog = CategoriaFormDialog(
      userId: userId,
      initialValorReal: initialValorReal,
      initialNome: initialNome,
      title: title,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tiposProdutoProvider(
            userId,
          ).overrideWith((ref) async => [tipoPadrao]),
        ],
        child: MaterialApp(
          home: viaSheet
              ? Scaffold(
                  body: Builder(
                    builder: (context) => TextButton(
                      onPressed: () {
                        Navigator.of(context)
                            .push<CategoriaFormResult>(
                              MaterialPageRoute(
                                fullscreenDialog: true,
                                builder: (_) => Scaffold(body: dialog),
                              ),
                            )
                            .then((r) => lastCategoriaFormSaveResult = r);
                      },
                      child: const Text('Abrir'),
                    ),
                  ),
                )
              : Scaffold(body: dialog),
        ),
      ),
    );
    if (viaSheet) {
      await tester.tap(find.text('Abrir'));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('valor por hectare é visível e obrigatório', (tester) async {
    await pumpDialog(tester, viaSheet: true);

    expect(find.text('Valor por hectare'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Categoria teste');
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(lastCategoriaFormSaveResult, isNull);
    expect(find.text('Informe o valor por hectare'), findsOneWidget);
  });

  testWidgets('valor inválido não salva e exibe erro', (tester) async {
    await pumpDialog(tester, viaSheet: true);

    await tester.enterText(find.byType(TextFormField).first, 'Categoria teste');
    await tester.enterText(find.byType(TextFormField).at(1), 'abc');
    await tester.ensureVisible(find.text('Salvar'));
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(find.byType(CategoriaFormDialog), findsOneWidget);
    expect(lastCategoriaFormSaveResult, isNull);
    expect(find.text('Valor inválido'), findsOneWidget);
  });

  testWidgets('salvar preserva o valor ao editar', (tester) async {
    await pumpDialog(
      tester,
      initialNome: 'Categoria existente',
      initialValorReal: 99.5,
      title: 'Editar categoria',
      viaSheet: true,
    );

    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(lastCategoriaFormSaveResult!.valorReferencia, 99.5);
  });

  test('parseValorBr entende milhar e decimal em pt-BR', () {
    expect(CategoriaGlobal.parseValorBr('1.500'), 1500);
    expect(CategoriaGlobal.parseValorBr('1.500,50'), 1500.5);
    expect(CategoriaGlobal.parseValorBr('99,5'), 99.5);
    expect(CategoriaGlobal.parseValorBr('99.5'), 99.5);
    expect(CategoriaGlobal.parseValorBr('abc'), isNull);
  });
}
