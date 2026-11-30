import 'dart:convert';

import '../../../core/html_templates/relatorio_html_renderer.dart';
import '../../../core/media/occurrence_photo_remote.dart';
import '../../../core/router/app_routes.dart';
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

/// Linhas do relatório com a foto de capa embutida. Baixa o que faltar; sem o
/// arquivo, a linha segue sem foto. ADR-070.
Future<List<Map<String, dynamic>>> linkedOccurrenceReportRowsWithPhotos(
  List<ProducerLinkedOccurrence> occurrences, {
  Future<int> Function({
        required String ownerUserId,
        required String occurrenceId,
        required Iterable<String> storedPaths,
      })
      download =
      downloadOccurrencePhotos,
  Future<String?> Function(String? path) encode =
      RelatorioHtmlRenderer.photoPathToBase64,
}) async {
  final rows = linkedOccurrenceReportRows(occurrences);
  var emptyHanded = 0;
  for (var i = 0; i < rows.length; i++) {
    final record = occurrences[i].record;
    final paths = occurrenceStoredPhotoPaths(
      record['photo_path'],
      record['fotos_categorias_json'],
    );
    if (paths.isEmpty) continue;
    final cover = paths.first;
    var image = await encode(cover);
    // Sem rede, insistir em cada ocorrência só atrasa o relatório.
    if (image == null &&
        emptyHanded < OccurrencePhotoRemote.maxConsecutiveFailures) {
      final arrived = await download(
        ownerUserId: record['user_id'] as String? ?? '',
        occurrenceId: occurrences[i].id,
        storedPaths: [cover],
      );
      emptyHanded = arrived == 0 ? emptyHanded + 1 : 0;
      image = await encode(cover);
    }
    if (image != null) rows[i]['foto_base64'] = image;
  }
  return rows;
}

/// Relatórios que a ficha mostra. Sem relatório salvo, mas com ocorrências
/// liberadas em relatórios, oferece a lista delas.
List<ProducerLinkedReport> linkedReportsToShow(ProducerLinkedClient client) {
  if (client.reports.isNotEmpty) return client.reports;
  if (!client.link.share.reports || client.occurrences.isEmpty) {
    return const [];
  }
  return [
    ProducerLinkedReport(
      id: 'vinculo-ocorrencias-${client.link.clientId}',
      title: 'Relatório das ocorrências',
      farmName: client.name,
      createdAt: client.occurrences.first.createdAt,
    ),
  ];
}

/// Endereço do mapa que abre a cópia do talhão compartilhado.
String linkedFieldMapLocation({
  required String fieldId,
  required String farmId,
  required String clientId,
  bool ndvi = false,
}) {
  return Uri(
    path: AppRoutes.map,
    queryParameters: {
      'modo': 'vinculo',
      'drawingId': fieldId,
      'fazendaId': farmId,
      if (clientId.isNotEmpty) 'clienteId': clientId,
      if (ndvi) 'ndvi': '1',
    },
  ).toString();
}
