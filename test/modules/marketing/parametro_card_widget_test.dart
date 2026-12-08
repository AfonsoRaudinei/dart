import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/ui/sheets/sheet_tokens.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/parametro_comparativo.dart';
import 'package:soloforte_app/modules/marketing/presentation/models/novo_case_comparacao.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/novo_case_antes_depois_section.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/parametro_card.dart';

Widget _blueThemeApp(Widget child) {
  return MaterialApp(
    theme: ThemeData(
      extensions: const [SoloForteThemeExtension(themeId: 'blue')],
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets('ParametroCard propaga testemunha e teste do produto', (
    tester,
  ) async {
    ParametroComparativo? changed;
    var selected = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ParametroCard(
            parametro: const ParametroComparativo(
              id: 'param-1',
              titulo: '',
              testemunha: 0,
              teste: 0,
            ),
            selected: selected,
            onChanged: (parametro) => changed = parametro,
            onDelete: () {},
            onTap: () => selected = true,
          ),
        ),
      ),
    );

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), 'Número de Grãos');
    await tester.enterText(fields.at(1), '10');
    await tester.enterText(fields.at(2), '12');
    await tester.pump();

    expect(selected, isTrue);
    expect(changed, isNotNull);
    expect(changed!.titulo, 'Número de Grãos');
    expect(changed!.testemunha, 10);
    expect(changed!.teste, 12);
    expect(changed!.deltaPercent, 20);
  });

  testWidgets('Antes/Depois propaga o valor de Teste produto pelo parametro', (
    tester,
  ) async {
    ParametroComparativo current = const ParametroComparativo(
      id: 'param-1',
      titulo: '',
      testemunha: 0,
      teste: 0,
    );
    final conclusaoCtrl = TextEditingController();
    addTearDown(conclusaoCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return SingleChildScrollView(
                child: NovoCaseAntesDepoisSection(
                  comparacoes: [
                    NovoCaseComparacao(
                      id: 'cmp-1',
                      fotoAntesUrl: 'https://example.com/antes.jpg',
                      fotoDepoisUrl: 'https://example.com/depois.jpg',
                      parametros: [current],
                      parametroSelecionadoId: current.id,
                    ),
                  ],
                  produtoUtilizado: 'Produto teste',
                  hasConclusao: false,
                  conclusaoCtrl: conclusaoCtrl,
                  onAddComparacao: () {},
                  onRemoveComparacao: (_) {},
                  onComparacaoChanged: (_, comparacao) {
                    if (comparacao.parametros.isNotEmpty) {
                      setState(() => current = comparacao.parametros.first);
                    }
                  },
                  onAddParametro: (_) {},
                  onParametroChanged: (_, parametro) {
                    setState(() => current = parametro);
                  },
                  onDeleteParametro: (_, __) {},
                  onSelectParametro: (_, __) {},
                  onAddConclusao: () {},
                  onRemoveConclusao: () {},
                  modo: ModoComparativoAvaliacao.antesDepois,
                  onModoChanged: (_) {},
                ),
              );
            },
          ),
        ),
      ),
    );

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(7));

    await tester.enterText(fields.at(0), 'Vagens por Planta');
    await tester.enterText(fields.at(1), '38');
    await tester.enterText(fields.at(2), '47');
    await tester.pump();

    expect(current.titulo, 'Vagens por Planta');
    expect(current.testemunha, 38);
    expect(current.teste, 47);
    expect(current.deltaPercent, closeTo(23.68, 0.01));
  });

  testWidgets(
    'perfil azul: ParametroCard usa card iOS claro e texto titleColor',
    (tester) async {
      await tester.pumpWidget(
        _blueThemeApp(
          ParametroCard(
            parametro: const ParametroComparativo(
              id: 'param-blue',
              titulo: '',
              testemunha: 0,
              teste: 0,
            ),
            selected: false,
            onChanged: (_) {},
            onDelete: () {},
            onTap: () {},
          ),
        ),
      );

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color ==
                  SoloForteSheetSkinIos.cardBackground,
        ),
        findsWidgets,
      );

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color ==
                  SoloForteSheetTokens.inputBackground,
        ),
        findsNothing,
      );

      final editable = tester.widget<EditableText>(
        find.descendant(
          of: find.byType(TextFormField).first,
          matching: find.byType(EditableText),
        ),
      );
      expect(editable.style.color, SoloForteSheetSkinIos.titleColor);
    },
  );
}
