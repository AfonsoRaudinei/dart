import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/calendar_marks.dart';
import 'package:soloforte_app/core/contracts/marketing_case_report_snapshot.dart';
import 'package:soloforte_app/modules/agenda/presentation/providers/agenda_calendar_marks_provider.dart';
import 'package:soloforte_app/modules/agenda/presentation/widgets/calendar_mark_visuals.dart';
import 'package:soloforte_app/modules/agenda/presentation/widgets/month_calendar_grid.dart';

CalendarMark _mark(String id, {String? clientId, double? lat, double? lng}) =>
    CalendarMark(
      id: id,
      kind: CalendarMarkKind.occurrence,
      date: DateTime(2026, 9, 21),
      title: 'Insetos',
      clientId: clientId,
      lat: lat,
      lng: lng,
    );

MarketingCaseReportSnapshot _case(String id, String? owner) =>
    MarketingCaseReportSnapshot(
      id: id,
      tipo: 'resultado',
      tipoLabel: 'Resultado',
      produtorFazenda: 'Fazenda',
      statusValue: 'published',
      criadoEm: DateTime.utc(2026, 9, 21, 12),
      lat: -10,
      lng: -48,
      ownerUserId: owner,
    );

void main() {
  test('calendário traz só os cases do próprio usuário e rascunhos', () {
    final marks = caseCalendarMarks([
      _case('meu', 'u1'),
      _case('rascunho', null),
      _case('alheio', 'u2'),
    ], 'u1');

    expect(marks.map((m) => m.id), ['meu', 'rascunho']);
    expect(marks.first.kind, CalendarMarkKind.marketingCase);
  });

  test(
    'filtros: cliente vale para marcadores; filtro de evento os esconde',
    () {
      final marks = [_mark('a', clientId: 'c1'), _mark('b', clientId: 'c2')];

      expect(
        filterCalendarMarks(
          marks,
          eventOnlyFilter: false,
          clientId: 'c2',
        ).single.id,
        'b',
      );
      expect(filterCalendarMarks(marks, eventOnlyFilter: true), isEmpty);
      expect(filterCalendarMarks(marks, eventOnlyFilter: false), marks);
    },
  );

  test('abre o mapa só quando há coordenada', () {
    expect(
      calendarMarkMapRoute(_mark('a', lat: -10.5, lng: -48.2)),
      '/map?modo=foco&lat=-10.5&lng=-48.2',
    );
    expect(calendarMarkMapRoute(_mark('b')), isNull);
    expect(calendarMarkMapRoute(_mark('c', lat: 0, lng: 0)), isNull);
  });

  testWidgets('grade marca o dia sem estourar em tela estreita', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: MonthCalendarGrid(
                month: DateTime(2026, 9),
                eventsByDay: const {},
                marksByDay: const {
                  21: {
                    CalendarMarkKind.occurrence,
                    CalendarMarkKind.marketingCase,
                  },
                },
                onDayTap: (_) {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const Key('calendar-mark-21-occurrence')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('calendar-mark-21-marketingCase')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('calendar-mark-20-occurrence')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
