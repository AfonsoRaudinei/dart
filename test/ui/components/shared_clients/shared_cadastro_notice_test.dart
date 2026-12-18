import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/components/shared_clients/shared_cadastro_notice.dart';

void main() {
  testWidgets('mostra o nome de quem compartilhou', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SharedCadastroNoticeBanner(sharedByName: 'Consultor Dono'),
        ),
      ),
    );

    expect(
      find.text('Dados compartilhados por Consultor Dono.'),
      findsOneWidget,
    );
    final text = tester.widget<Text>(
      find.text('Dados compartilhados por Consultor Dono.'),
    );
    expect(text.style?.color, const Color(0xFFFF3B30));
  });

  testWidgets('sem nome o aviso continua curto', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SharedCadastroNoticeBanner())),
    );

    expect(find.text('Dados compartilhados.'), findsOneWidget);
  });
}
