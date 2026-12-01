import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/contracts/i_soy_manejo_confirmations.dart';
import 'package:soloforte_app/core/contracts/i_soy_manejo_confirmations_provider.dart';
import 'package:soloforte_app/core/domain/soy_manejo_confirmation.dart';
import 'package:soloforte_app/core/domain/soy_manejo_schedule.dart';
import 'package:soloforte_app/core/ui/soy_manejo/soy_manejo_sheet.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  // Plantio 28/10: emergência 02/11, pós-emergente 27/11, fungicida 1 02/12.
  final cronograma = calcularCronogramaSoja(
    dataPlantioIso: '2026-10-28',
    cicloDias: 110,
  );
  final today = DateTime(2026, 11, 28);

  Future<void> pump(WidgetTester tester, _FakeConfirmations fake) async {
    tester.view.physicalSize = const Size(1200, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [soyManejoConfirmationsProvider.overrideWithValue(fake)],
        child: MaterialApp(
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: SoyManejoSheetBody(
              drawingId: 'vinc_talhao-1',
              title: 'Talhão 1',
              cycleKey: 'safra:2026/2027',
              cronograma: cronograma,
              pendingMessage: 'sem datas',
              today: today,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inStage(SoyManejoStageKind kind, Finder finder) => find.descendant(
    of: find.byKey(Key('soy-manejo-${kind.name}')),
    matching: finder,
  );

  testWidgets('ação passada pede confirmação e futura fica programada', (
    tester,
  ) async {
    await pump(tester, _FakeConfirmations());

    expect(
      inStage(
        SoyManejoStageKind.posEmergente,
        find.text('Aguardando confirmação'),
      ),
      findsOneWidget,
    );
    expect(
      inStage(SoyManejoStageKind.fungicida1, find.text('Programada')),
      findsOneWidget,
    );
    expect(find.text('Feita'), findsNothing);
  });

  testWidgets('Foi feita grava a data real e mostra quem respondeu', (
    tester,
  ) async {
    final fake = _FakeConfirmations();
    await pump(tester, fake);

    await tester.tap(
      find.byKey(const Key('soy-manejo-done-posEmergente')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(fake.records.single.doneDate, '2026-11-28');
    expect(
      inStage(SoyManejoStageKind.posEmergente, find.text('Feita')),
      findsOneWidget,
    );
    expect(
      find.textContaining('Respondido por você em'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('soy-manejo-done-posEmergente')),
      findsNothing,
    );
  });

  testWidgets('corrigir para Não foi feita guarda motivo e histórico', (
    tester,
  ) async {
    final fake = _FakeConfirmations()
      ..records.add(
        SoyManejoConfirmation(
          id: 'consultor',
          fieldId: 'talhao-1',
          cycleKey: 'safra:2026/2027',
          stage: 'posEmergente',
          done: true,
          doneDate: '2026-11-27',
          reason: null,
          answeredBy: 'outro',
          answeredByName: 'Raudinei',
          answeredByRole: 'consultor',
          answeredAt: DateTime.utc(2026, 11, 27, 12),
        ),
      );
    await pump(tester, fake);
    expect(find.textContaining('Raudinei (consultor)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('soy-manejo-edit-posEmergente')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('soy-manejo-not-done-posEmergente')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('soy-manejo-reason')),
      'Choveu',
    );
    await tester.tap(find.byKey(const Key('soy-manejo-reason-save')));
    await tester.pumpAndSettle();

    expect(
      inStage(SoyManejoStageKind.posEmergente, find.text('Não feita')),
      findsOneWidget,
    );
    expect(find.textContaining('Motivo: Choveu'), findsOneWidget);
    expect(find.text('Respostas anteriores (1)'), findsOneWidget);
  });

  testWidgets('cancelar o motivo não grava nada', (tester) async {
    final fake = _FakeConfirmations();
    await pump(tester, fake);

    await tester.tap(
      find.byKey(const Key('soy-manejo-not-done-posEmergente')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(fake.records, isEmpty);
  });
}

class _FakeConfirmations implements ISoyManejoConfirmations {
  final records = <SoyManejoConfirmation>[];

  @override
  String get currentUserId => 'eu';

  @override
  Future<SoyManejoConfirmationBook> loadAll() async =>
      SoyManejoConfirmationBook(records);

  @override
  Future<void> refresh() async {}

  @override
  Future<void> answer({
    required String drawingId,
    required String cycleKey,
    required SoyManejoStageKind stage,
    required bool done,
    String? doneDate,
    String? reason,
  }) async {
    records.add(
      SoyManejoConfirmation(
        id: 'r${records.length}',
        fieldId: soyManejoFieldId(drawingId),
        cycleKey: cycleKey,
        stage: stage.name,
        done: done,
        doneDate: doneDate,
        reason: reason == null || reason.isEmpty ? null : reason,
        answeredBy: currentUserId,
        answeredByName: '',
        answeredByRole: '',
        answeredAt: DateTime.utc(2026, 11, 28, 12, records.length),
      ),
    );
  }
}
