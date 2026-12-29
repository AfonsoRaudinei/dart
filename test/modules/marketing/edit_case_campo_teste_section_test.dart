import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/edit_case_campo_teste_section.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('EditCaseCampoTesteSection', () {
    testWidgets('sem teste e com callback mostra o botão e dispara', (
      tester,
    ) async {
      var chamadas = 0;
      await tester.pumpWidget(
        _wrap(
          EditCaseCampoTesteSection(
            vinculado: false,
            resumo: 'Teste · 10 ha',
            titleColor: Colors.black,
            onDesenhar: () => chamadas++,
          ),
        ),
      );

      expect(find.text('CAMPO DE TESTE'), findsOneWidget);
      expect(find.text('Desenhar campo de teste'), findsOneWidget);
      expect(
        find.byKey(const Key('edit_case_campo_teste_resumo')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('edit_case_desenhar_campo_teste_btn')),
      );
      expect(chamadas, 1);
    });

    testWidgets('com teste vinculado mostra o resumo e esconde o botão', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          EditCaseCampoTesteSection(
            vinculado: true,
            resumo: 'Teste Sheric · 108.77 ha',
            titleColor: Colors.black,
            onDesenhar: () {},
          ),
        ),
      );

      expect(find.text('Teste Sheric · 108.77 ha'), findsOneWidget);
      expect(find.text('Desenhar campo de teste'), findsNothing);
    });

    testWidgets('sem teste e sem callback não mostra nada', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const EditCaseCampoTesteSection(
            vinculado: false,
            resumo: '',
            titleColor: Colors.black,
          ),
        ),
      );

      expect(find.text('CAMPO DE TESTE'), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });
  });
}
