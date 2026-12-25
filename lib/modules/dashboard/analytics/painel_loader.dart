import '../../../core/contracts/i_client_lookup.dart';
import '../../../core/contracts/i_farm_lookup.dart';
import '../../../core/contracts/i_field_lookup.dart';
import '../../../core/contracts/i_ndvi_latest_lookup.dart';
import '../../../core/contracts/i_occurrence_read.dart';
import '../../../core/contracts/i_visit_session_lookup.dart';
import '../../../core/domain/point_in_field_geometry.dart';
import 'painel_aggregate.dart';
import 'painel_models.dart';

/// Lê os contratos e agrega. Não grava nada.
Future<PainelSnapshot> loadPainelSnapshot({
  required IClientLookup clients,
  required IOccurrenceRead occurrences,
  required IFieldLookup fields,
  required IFarmLookup farms,
  required IVisitSessionLookup visits,
  INdviLatestLookup? ndvi,
  String? clientId,
  required DateTime now,
}) async {
  final window = PainelWindow.ending(now);

  List<ClientSummary>? clientList;
  Object? clientError;
  try {
    clientList = await clients.listAtivos();
  } catch (error) {
    clientError = error;
  }

  List<FieldSummary>? fieldList;
  Object? fieldError;
  try {
    fieldList = await fields.listAll();
  } catch (error) {
    fieldError = error;
  }

  List<VisitSessionSummary>? visitList;
  Object? visitError;
  try {
    final finished = await visits.listFinished();
    final active = await visits.getActiveSession();
    final byId = {for (final visit in finished) visit.id: visit};
    if (active != null) byId[active.id] = active;
    visitList = byId.values.toList();
  } catch (error) {
    visitError = error;
  }

  final options = [
    for (final client in clientList ?? const <ClientSummary>[])
      PainelClientOption(id: client.id, name: client.name),
  ];
  ClientSummary? selected;
  if (clientList != null && clientId != null && clientId.isNotEmpty) {
    for (final client in clientList) {
      if (client.id == clientId) {
        selected = client;
        break;
      }
    }
  }

  if (clientList == null || selected == null) {
    return buildPainelSnapshot(
      window: window,
      occurrences: clientList == null ? null : const [],
      fields: fieldList,
      farms: const [],
      visits: visitList,
      clients: options,
      occurrenceError: clientError,
      fieldError: fieldError,
      visitError: visitError,
    );
  }

  List<OccurrenceSummary>? occurrenceList;
  Object? occurrenceError;
  final farmList = <FarmSummary>[];
  try {
    final batch = await occurrences.getByClientId(selected.id);
    occurrenceList = {
      for (final occurrence in batch) occurrence.id: occurrence,
    }.values.toList();
  } catch (error) {
    occurrenceError = error;
  }

  try {
    farmList.addAll(await farms.getFarmsByClient(selected.id));
  } catch (_) {
    // Sem fazendas, o talhão ainda entra pelo cliente ou pela ocorrência.
  }

  if (fieldList != null) {
    fieldList = painelClientFields(
      clientId: selected.id,
      fields: fieldList,
      farms: farmList,
      occurrences: occurrenceList,
    );
    if (occurrenceList != null) {
      occurrenceList = painelLinkByPin(occurrenceList, fieldList);
    }
  }

  if (visitList != null) {
    visitList = [
      for (final visit in visitList)
        if (visit.producerId == selected.id) visit,
    ];
  }

  final ndviByField = await _ndviForStages(
    ndvi: ndvi,
    occurrences: occurrenceList,
    window: window,
  );

  return buildPainelSnapshot(
    window: window,
    occurrences: occurrenceList,
    fields: fieldList,
    farms: farmList,
    visits: visitList,
    clients: options,
    clientId: selected.id,
    clientName: selected.name,
    ndviByField: ndviByField,
    occurrenceError: occurrenceError,
    fieldError: fieldError,
    visitError: visitError,
  );
}

/// Talhões do cliente: pelo `clientId` do desenho, pela fazenda ou pelo
/// `fieldId` de alguma ocorrência dele.
List<FieldSummary> painelClientFields({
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

/// Ocorrência gravada sem talhão entra no talhão do cliente que contém o pino.
/// Nada é gravado.
List<OccurrenceSummary> painelLinkByPin(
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

/// Talhões consultados ao mesmo tempo: cada um pode ir ao satélite, que tem
/// limite de uso.
const int kPainelNdviConcurrency = 3;

Future<Map<String, FieldNdvi>> _ndviForStages({
  required INdviLatestLookup? ndvi,
  required List<OccurrenceSummary>? occurrences,
  required PainelWindow window,
}) async {
  if (ndvi == null || occurrences == null) return const {};
  final fieldIds = <String>{};
  for (final occurrence in occurrences) {
    final at = occurrence.registradaEm;
    if (at == null || !window.contains(at)) continue;
    final stage = occurrence.estadioFenologico?.trim() ?? '';
    final fieldId = occurrence.fieldId?.trim() ?? '';
    if (stage.isEmpty || fieldId.isEmpty) continue;
    fieldIds.add(fieldId);
  }

  final byField = <String, FieldNdvi>{};
  final pending = fieldIds.toList();
  Future<void> worker() async {
    while (pending.isNotEmpty) {
      final fieldId = pending.removeAt(0);
      try {
        final image = await ndvi.getLatest(fieldId);
        if (image == null) continue;
        // 0/0/0 é amostragem que falhou, não um talhão com NDVI zero.
        if (image.ndviMin == 0 && image.ndviMax == 0 && image.ndviMean == 0) {
          continue;
        }
        byField[fieldId] = FieldNdvi(
          imageDate: image.imageDate,
          ndviMean: image.ndviMean,
        );
      } catch (_) {
        // Uma imagem que falhou não apaga o estádio do talhão.
      }
    }
  }

  await Future.wait([
    for (var i = 0; i < kPainelNdviConcurrency; i++) worker(),
  ]);
  return byField;
}
