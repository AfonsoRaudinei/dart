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
        'id': occurrence.id,
        'type': occurrence.urgency ?? 'Info',
        'category': occurrence.category ?? 'outro',
        'description': occurrence.title,
        'created_at': occurrence.createdAt.toUtc().toIso8601String(),
        if (occurrence.latitude != null) 'latitude': occurrence.latitude,
        if (occurrence.longitude != null) 'longitude': occurrence.longitude,
      },
  ];
}
