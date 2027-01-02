import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_list_sheet.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets(
    'estádio longo com cultivar cabe no card do histórico sem overflow',
    (tester) async {
      final occurrence = Occurrence(
        id: 'occ-historico-longo',
        type: 'Média',
        description: '',
        status: 'draft',
        category: 'daninhas',
        estadioFenologico: 'V4',
        dataPlantio: '2026-11-28',
        dataEmergencia: '2026-12-02',
        cultivar: 'Domínio',
        createdAt: DateTime.utc(2026, 12, 25, 12, 29),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 330,
                child: OccurrenceHistoryListTile(
                  occurrence: occurrence,
                  isCurrent: true,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('V4'), findsOneWidget);
      expect(find.text('Domínio'), findsOneWidget);
    },
  );

  testWidgets('showCategoryIcon false tira os emojis e mantém o nome', (
    tester,
  ) async {
    final occurrence = Occurrence(
      id: 'occ-sem-icone',
      type: 'Média',
      description: '',
      status: 'draft',
      category: 'nutricional',
      createdAt: DateTime.utc(2026, 12, 22, 16, 50),
    );
    final emoji = OccurrenceCategory.nutricional.emoji;

    Future<void> pump(bool showCategoryIcon) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 330,
                child: OccurrenceHistoryListTile(
                  occurrence: occurrence,
                  showCategoryIcon: showCategoryIcon,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pump(true);
    expect(find.text(emoji), findsWidgets);

    await pump(false);
    expect(find.text(emoji), findsNothing);
    expect(find.text(OccurrenceCategory.nutricional.label), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
