import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/calendar_marks.dart';
import '../../../../core/contracts/marketing_case_report_snapshot.dart';
import '../../../../core/contracts/marketing_case_reports_list_provider.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/utils/app_logger.dart';

/// Ocorrências e cases do calendário (ADR-073). Só leitura: nada vira evento.
final agendaCalendarMarksProvider = Provider.autoDispose<List<CalendarMark>>((
  ref,
) {
  final occurrences =
      ref.watch(calendarOccurrenceMarksProvider).valueOrNull ??
      const <CalendarMark>[];

  var cases = const <MarketingCaseReportSnapshot>[];
  try {
    cases = ref.watch(marketingCaseReportsListProvider).valueOrNull ?? cases;
  } catch (error) {
    AppLogger.warning(
      'Calendário sem cases',
      tag: 'AgendaCalendar',
      error: error,
    );
  }

  return [
    ...occurrences,
    ...caseCalendarMarks(cases, LocalSessionIdentity.resolveUserId()),
  ];
});

/// Cases do próprio usuário. Dono vazio é rascunho local ainda sem envio.
List<CalendarMark> caseCalendarMarks(
  List<MarketingCaseReportSnapshot> cases,
  String userId,
) {
  return [
    for (final item in cases)
      if ((item.ownerUserId ?? '').isEmpty || item.ownerUserId == userId)
        CalendarMark(
          id: item.id,
          kind: CalendarMarkKind.marketingCase,
          date: item.criadoEm.toLocal(),
          title: 'Case · ${item.tipoLabel}',
          subtitle: item.produtorFazenda.trim().isEmpty
              ? null
              : item.produtorFazenda.trim(),
          clientId: item.clientId,
          lat: item.lat,
          lng: item.lng,
        ),
  ];
}

/// Filtro por tipo, situação ou fazenda só existe em evento: esconde marcadores.
/// O filtro por cliente vale para os dois.
List<CalendarMark> filterCalendarMarks(
  List<CalendarMark> marks, {
  required bool eventOnlyFilter,
  String? clientId,
}) {
  if (eventOnlyFilter) return const [];
  if (clientId == null) return marks;
  return marks.where((mark) => mark.clientId == clientId).toList();
}
