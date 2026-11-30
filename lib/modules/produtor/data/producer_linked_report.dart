import 'dart:convert';

import 'producer_link_models.dart';

ProducerLinkedReport linkedReportFromRemote(Map<String, dynamic> report) {
  final title = (report['titulo'] as String?)?.trim();
  final createdAt = DateTime.parse(report['created_at'] as String).toLocal();
  return ProducerLinkedReport(
    id: report['id'] as String,
    title: title?.isNotEmpty == true ? title! : 'Relatório técnico',
    farmName: 'Criado em ${_formatDate(createdAt)}',
    createdAt: createdAt,
    occurrenceIds: occurrenceIdsFromRemote(report['occurrence_ids']),
  );
}

String _formatDate(DateTime value) {
  final day = value.day.toString().padLeft(2, '0');
  final month = value.month.toString().padLeft(2, '0');
  return '$day/$month/${value.year}';
}

/// JSON texto ou lista. Id vazio não entra.
List<String> occurrenceIdsFromRemote(Object? raw) {
  final values = switch (raw) {
    List<dynamic> list => list,
    String text when text.trim().isNotEmpty => _decodeIdList(text),
    _ => const <dynamic>[],
  };
  return [
    for (final value in values)
      if (value != null && value.toString().trim().isNotEmpty)
        value.toString().trim(),
  ];
}

List<dynamic> _decodeIdList(String text) {
  try {
    final decoded = jsonDecode(text);
    return decoded is List ? decoded : const [];
  } catch (_) {
    return const [];
  }
}

/// Relatório com ids usa só essas ocorrências. Sem ids, usa o vínculo.
List<ProducerLinkedOccurrence> occurrencesForLinkedReport(
  ProducerLinkedReport report,
  List<ProducerLinkedOccurrence> occurrences,
) {
  if (report.occurrenceIds.isEmpty) return occurrences;
  final byId = {
    for (final occurrence in occurrences) occurrence.id: occurrence,
  };
  return [
    for (final id in report.occurrenceIds)
      if (byId[id] != null) byId[id]!,
  ];
}

/// Linhas do HTML oficial (`ocorrencias_lista.html`).
List<Map<String, dynamic>> linkedOccurrenceReportRows(
  List<ProducerLinkedOccurrence> occurrences,
) {
  return [
    for (final occurrence in occurrences)
      {
        ..._reportFields(occurrence.record),
        'id': occurrence.id,
        'type': occurrence.urgency ?? 'Info',
        'category': occurrence.category ?? 'outro',
        // O título é cortado para listas; o relatório leva o texto inteiro.
        'description': (occurrence.description ?? '').isNotEmpty
            ? occurrence.description
            : occurrence.title,
        'created_at': occurrence.createdAt.toUtc().toIso8601String(),
        if (occurrence.latitude != null) 'latitude': occurrence.latitude,
        if (occurrence.longitude != null) 'longitude': occurrence.longitude,
      },
  ];
}

/// O HTML lê os campos no formato do banco local: JSON em texto e 0 ou 1.
Map<String, dynamic> _reportFields(Map<String, dynamic> record) {
  return {
    for (final entry in record.entries)
      if (entry.value != null)
        entry.key: switch (entry.value) {
          final bool value => value ? 1 : 0,
          final Map<dynamic, dynamic> value => jsonEncode(value),
          final List<dynamic> value => jsonEncode(value),
          final value => value,
        },
  };
}
