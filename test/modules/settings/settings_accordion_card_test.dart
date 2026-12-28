import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/settings/presentation/widgets/settings_accordion_card.dart';

Widget _host() => const ProviderScope(
  child: MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          SettingsAccordionCard(
            id: 'a',
            icon: Icons.circle,
            accent: Colors.blue,
            title: 'Aparência',
            summary: 'Azul',
            children: [Text('conteudo-a')],
          ),
          SettingsAccordionCard(
            id: 'b',
            icon: Icons.circle,
            accent: Colors.blue,
            title: 'Mapa',
            summary: 'Pinos',
            children: [Text('conteudo-b')],
          ),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets('começa fechada e mostra o resumo', (tester) async {
    await tester.pumpWidget(_host());
    expect(find.text('Azul'), findsOneWidget);
    expect(find.text('conteudo-a'), findsNothing);
  });

  testWidgets('abre ao tocar e fecha a outra (uma por vez)', (tester) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.byKey(const Key('settings_accordion_header_a')));
    await tester.pumpAndSettle();
    expect(find.text('conteudo-a'), findsOneWidget);
    expect(find.text('Azul'), findsNothing);

    await tester.tap(find.byKey(const Key('settings_accordion_header_b')));
    await tester.pumpAndSettle();
    expect(find.text('conteudo-b'), findsOneWidget);
    expect(find.text('conteudo-a'), findsNothing);
    expect(find.text('Azul'), findsOneWidget);
  });

  testWidgets('tocar de novo fecha', (tester) async {
    await tester.pumpWidget(_host());
    final h = find.byKey(const Key('settings_accordion_header_a'));
    await tester.tap(h);
    await tester.pumpAndSettle();
    await tester.tap(h);
    await tester.pumpAndSettle();
    expect(find.text('conteudo-a'), findsNothing);
  });
}
