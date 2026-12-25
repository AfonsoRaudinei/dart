// Talhões de um cliente e vínculo da ocorrência pelo pino. ADR-077 · ADR-084.
//
// Regra única para o Resumo da lavoura e os Relatórios: os dois mostram os
// mesmos talhões e as mesmas ocorrências. Só leitura — nada é gravado.

import '../contracts/i_farm_lookup.dart';
import '../contracts/i_field_lookup.dart';
import '../contracts/i_occurrence_read.dart';
import 'point_in_field_geometry.dart';

/// Talhões do cliente: pelo `clientId` do desenho, pela fazenda ou pelo
/// `fieldId` de alguma ocorrência dele.
List<FieldSummary> clientScopedFields({
  required String clientId,
  required List<FieldSummary> fields,
  required List<FarmSummary> farms,
  required List<OccurrenceSummary>? occurrences,
}) {
  final farmIds = farms.map((farm) => farm.id).toSet();
  final used = {
    for (final occurrence in occurrences ?? const <OccurrenceSummary>[])
      if ((occurrence.fieldId?.trim() ?? '').isNotEmpty)
        occurrence.fieldId!.trim(),
  };
  return [
    for (final field in fields)
      if (field.clientId == clientId ||
          farmIds.contains(field.farmId) ||
          used.contains(field.id))
        field,
  ];
}

/// Ocorrência gravada sem talhão entra no menor talhão que contém o pino.
/// Cópia em memória; nada é gravado.
List<OccurrenceSummary> linkOccurrencesByPin(
  List<OccurrenceSummary> occurrences,
  List<FieldSummary> fields,
) {
  return [for (final occurrence in occurrences) _linkOne(occurrence, fields)];
}

OccurrenceSummary _linkOne(
  OccurrenceSummary occurrence,
  List<FieldSummary> fields,
) {
  final lat = occurrence.lat;
  final lng = occurrence.lng;
  if ((occurrence.fieldId?.trim() ?? '').isNotEmpty ||
      lat == null ||
      lng == null) {
    return occurrence;
  }
  final field = smallestFieldAt(fields, lat: lat, lng: lng);
  return field == null ? occurrence : occurrence.withFieldId(field.id);
}
