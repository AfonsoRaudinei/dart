import '../../../../core/contracts/i_field_lookup.dart';
import '../../../../core/domain/point_in_field_geometry.dart';
import 'occurrence.dart';
import 'occurrence_plantio_context.dart';

/// Mesma regra de [occurrencePinReportIsLive], sem importar o relatório do pin.
bool _plantioHistoryIsLive(Occurrence occurrence) {
  final status = occurrence.syncStatus.trim().toLowerCase();
  if (status == 'deleted' || status == 'deleted_local') return false;
  if ((occurrence.deletedAt?.trim() ?? '').isNotEmpty) return false;
  if ((occurrence.status ?? '').trim() != 'draft') return true;
  if (occurrence.description.trim().isNotEmpty) return true;
  if ((occurrence.category ?? '').trim().isNotEmpty) return true;
  return false;
}

/// Safra canônica `AAAA/AAAA+1`, para `2026/27` e `2026/2027` caírem juntas.
String canonicalPlantioSafra(Occurrence occurrence) {
  final raw = plantioOccurrenceSafra(occurrence);
  final match = RegExp(r'^\s*(\d{4})\s*/').firstMatch(raw);
  if (match == null) return raw;
  final start = int.parse(match.group(1)!);
  return '$start/${start + 1}';
}

/// Talhão + safra. Null quando não é Plantio vivo com talhão.
String? plantioHistoryKey(Occurrence occurrence) {
  if (!isPlantioOccurrence(occurrence)) return null;
  if (!_plantioHistoryIsLive(occurrence)) return null;
  final fieldId = occurrence.fieldId?.trim() ?? '';
  if (fieldId.isEmpty) return null;
  return 'plantio:$fieldId:${canonicalPlantioSafra(occurrence)}';
}

/// Chave do cartão, do pin e do capítulo: histórico de plantio ou o pin.
String occurrenceReportCollapseKey(Occurrence occurrence) =>
    plantioHistoryKey(occurrence) ?? resolveOccurrenceGroupId(occurrence);

/// Data do passo: início do plantio, senão a data do registro.
DateTime plantioReportStepDate(Occurrence occurrence) {
  final parsed = DateTime.tryParse(occurrence.dataPlantio?.trim() ?? '');
  return parsed ?? occurrence.createdAt;
}

/// Plantio mais recente: criação, desempate pela edição (ADR-059).
bool plantioOccurrenceIsNewer(Occurrence candidate, Occurrence current) {
  final created = candidate.createdAt.compareTo(current.createdAt);
  if (created != 0) return created > 0;
  return candidate.updatedAt.isAfter(current.updatedAt);
}

/// Histórico do talhão na safra, do plantio mais antigo ao mais recente.
List<Occurrence> plantioHistorySequence(
  Iterable<Occurrence> rows,
  Occurrence anchor,
) {
  final key = plantioHistoryKey(anchor);
  if (key == null) return [anchor];
  final live = <Occurrence>[
    for (final row in rows)
      if (plantioHistoryKey(row) == key) row,
  ];
  if (live.every((row) => row.id != anchor.id) &&
      _plantioHistoryIsLive(anchor)) {
    live.add(anchor);
  }
  live.sort((a, b) {
    final byDate = plantioReportStepDate(a).compareTo(plantioReportStepDate(b));
    if (byDate != 0) return byDate;
    return a.createdAt.compareTo(b.createdAt);
  });
  return live;
}

/// `field_id` gravado vence. Sem ele, o talhão do mesmo cliente que contém o ponto.
List<Occurrence> enrichPlantioFieldIds(
  Iterable<Occurrence> occurrences,
  Iterable<FieldSummary> fields,
) {
  final byClient = <String, List<FieldSummary>>{};
  for (final field in fields) {
    final clientId = field.clientId?.trim() ?? '';
    if (clientId.isEmpty) continue;
    byClient.putIfAbsent(clientId, () => []).add(field);
  }
  return [
    for (final occurrence in occurrences)
      _plantioWithField(occurrence, byClient),
  ];
}

Occurrence _plantioWithField(
  Occurrence occurrence,
  Map<String, List<FieldSummary>> byClient,
) {
  if (!isPlantioOccurrence(occurrence)) return occurrence;
  if ((occurrence.fieldId?.trim() ?? '').isNotEmpty) return occurrence;
  final clientId = occurrence.clientId?.trim() ?? '';
  final lat = occurrence.lat;
  final lng = occurrence.long;
  if (clientId.isEmpty || lat == null || lng == null) return occurrence;
  final field = smallestFieldAt(
    byClient[clientId] ?? const [],
    lat: lat,
    lng: lng,
  );
  final fieldId = field?.id.trim() ?? '';
  if (fieldId.isEmpty) return occurrence;
  return occurrence.copyWith(fieldId: fieldId);
}

/// No mapa fica só o Plantio mais recente de cada talhão e safra.
List<Occurrence> collapsePlantioMapOccurrences(List<Occurrence> occurrences) {
  final latestByKey = <String, Occurrence>{};
  for (final occurrence in occurrences) {
    final key = plantioHistoryKey(occurrence);
    if (key == null) continue;
    final current = latestByKey[key];
    if (current == null || plantioOccurrenceIsNewer(occurrence, current)) {
      latestByKey[key] = occurrence;
    }
  }
  if (latestByKey.isEmpty) return occurrences;
  return [
    for (final occurrence in occurrences)
      if (plantioHistoryKey(occurrence) == null ||
          latestByKey[plantioHistoryKey(occurrence)]!.id == occurrence.id)
        occurrence,
  ];
}
