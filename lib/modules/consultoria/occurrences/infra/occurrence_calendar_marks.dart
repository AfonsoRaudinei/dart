import '../../../../core/contracts/calendar_marks.dart';
import '../data/occurrence_repository.dart';
import '../domain/occurrence.dart';

/// Ocorrências do usuário como marcadores do calendário (ADR-073).
Future<List<CalendarMark>> loadOccurrenceCalendarMarks(
  OccurrenceRepository repository,
) async {
  final occurrences = await repository.getAllAuthorizedOccurrences();
  return occurrences.map(occurrenceCalendarMark).toList();
}

CalendarMark occurrenceCalendarMark(Occurrence occurrence) {
  final category = OccurrenceCategory.fromString(
    occurrence.category ?? occurrence.type,
  );
  final description = occurrence.description.trim();
  return CalendarMark(
    id: occurrence.id,
    kind: CalendarMarkKind.occurrence,
    date: occurrence.createdAt.toLocal(),
    title: category.label,
    subtitle: description.isEmpty ? null : description,
    clientId: occurrence.clientId,
    lat: occurrence.lat,
    lng: occurrence.long,
  );
}
