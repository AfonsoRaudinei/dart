import 'occurrence.dart';
import 'occurrence_plantio_history.dart';

/// Ocorrência viva que entra no relatório do pin.
bool occurrencePinReportIsLive(Occurrence occurrence) {
  final status = occurrence.syncStatus.trim().toLowerCase();
  if (status == 'deleted' || status == 'deleted_local') return false;
  if ((occurrence.deletedAt?.trim() ?? '').isNotEmpty) return false;
  return !occurrencePinReportIsEmptyDraft(occurrence);
}

/// Stub de continuação ainda sem conteúdo. Não entra no relatório.
bool occurrencePinReportIsEmptyDraft(Occurrence occurrence) {
  if ((occurrence.status ?? '').trim() != 'draft') return false;
  if (occurrence.description.trim().isNotEmpty) return false;
  if ((occurrence.category ?? '').trim().isNotEmpty) return false;
  return true;
}

/// Sequência do pin: a primeira ocorrência e depois as continuações.
List<Occurrence> occurrencePinReportSequence(Iterable<Occurrence> rows) {
  final live = dedupeOccurrenceCopies(rows.where(occurrencePinReportIsLive))
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return live;
}

/// Um cartão por pin. O cartão mostra a ocorrência mais recente do grupo.
List<Occurrence> collapseOccurrencePinCards(
  List<Occurrence> occurrences, {
  required bool oldestFirst,
}) {
  final latestByGroup = <String, Occurrence>{};
  for (final occurrence in dedupeOccurrenceCopies(occurrences)) {
    if (!occurrencePinReportIsLive(occurrence)) continue;
    final groupId = occurrenceReportCollapseKey(occurrence);
    final current = latestByGroup[groupId];
    if (current == null || occurrence.createdAt.isAfter(current.createdAt)) {
      latestByGroup[groupId] = occurrence;
    }
  }
  final cards = latestByGroup.values.toList()
    ..sort((a, b) {
      final byDate = a.createdAt.compareTo(b.createdAt);
      return oldestFirst ? byDate : -byDate;
    });
  return cards;
}

/// Quantos registros vivos cada pin tem na lista informada.
Map<String, int> occurrencePinReportCounts(Iterable<Occurrence> rows) {
  final counts = <String, int>{};
  for (final occurrence in dedupeOccurrenceCopies(rows)) {
    if (!occurrencePinReportIsLive(occurrence)) continue;
    final groupId = occurrenceReportCollapseKey(occurrence);
    counts[groupId] = (counts[groupId] ?? 0) + 1;
  }
  return counts;
}

/// Linha curta do cartão. Vazia quando o pin tem um registro só.
String occurrencePinReportCountLabel(int count) {
  if (count <= 1) return '';
  return '$count registros neste pin';
}

/// Plantio fala do talhão. As outras categorias falam do pin.
String occurrenceReportCountLabel(Occurrence occurrence, int count) {
  if (count <= 1) return '';
  if (plantioHistoryKey(occurrence) != null) {
    return '$count plantios neste talhão';
  }
  return occurrencePinReportCountLabel(count);
}

/// Capítulo do combinado: um pin, ou um talhão e safra de Plantio.
String occurrencePinReportChapterKey(Occurrence occurrence) =>
    'ocorrencia:${occurrenceReportCollapseKey(occurrence)}';

/// Chaves antigas do combinado, pelo id e pelo pin de cada registro.
List<String> occurrencePinReportLegacyChapterKeys(
  Occurrence card,
  Iterable<Occurrence> rows,
) {
  final collapseKey = occurrenceReportCollapseKey(card);
  final canonical = 'ocorrencia:$collapseKey';
  final keys = <String>[];
  for (final row in rows) {
    if (!occurrencePinReportIsLive(row)) continue;
    if (occurrenceReportCollapseKey(row) != collapseKey) continue;
    for (final key in [
      'ocorrencia:${row.id}',
      'ocorrencia:${resolveOccurrenceGroupId(row)}',
    ]) {
      if (key != canonical && !keys.contains(key)) keys.add(key);
    }
  }
  return keys;
}
