import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/novo_case_form_helpers.dart';

void main() {
  testWidgets('campo numérico do case abre teclado com separador decimal', (
    tester,
  ) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: novoCaseTextInput(
            ctrl,
            'Produção',
            keyboardType: TextInputType.number,
          ),
        ),
      ),
    );

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType.decimal, isTrue);
  });
}
