import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/database/database_schema_downgrade_screen.dart';

void main() {
  testWidgets(
    'tela de downgrade mostra o texto ditado e não tem botão de prosseguir',
    (tester) async {
      await tester.pumpWidget(const DatabaseSchemaDowngradeScreen());

      expect(
        find.text(
          'Este app foi atualizado. Reinstale a versão mais recente para continuar.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(IconButton), findsNothing);
      expect(find.byType(ButtonStyleButton), findsNothing);
    },
  );
}
