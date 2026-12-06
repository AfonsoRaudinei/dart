import '../../../core/contracts/i_client_lookup.dart';
import '../../../core/contracts/i_farm_lookup.dart';
import '../../../core/contracts/i_field_lookup.dart';
import '../../../core/contracts/i_occurrence_read.dart';
import '../../../core/contracts/i_visit_session_lookup.dart';
import 'painel_aggregate.dart';
import 'painel_models.dart';

/// Lê os contratos e agrega. Não grava nada.
Future<PainelSnapshot> loadPainelSnapshot({
  required IClientLookup clients,
  required IOccurrenceRead occurrences,
  required IFieldLookup fields,
  required IFarmLookup farms,
  required IVisitSessionLookup visits,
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

  List<OccurrenceSummary>? occurrenceList;
  Object? occurrenceError = clientError;
  final farmList = <FarmSummary>[];
  if (clientList != null) {
    try {
      final batches = await Future.wait(
        clientList.map((client) => occurrences.getByClientId(client.id)),
      );
      final byId = <String, OccurrenceSummary>{};
      for (final batch in batches) {
        for (final occurrence in batch) {
          byId[occurrence.id] = occurrence;
        }
      }
      occurrenceList = byId.values.toList();
    } catch (error) {
      occurrenceError = error;
    }

    try {
      final batches = await Future.wait(
        clientList.map((client) => farms.getFarmsByClient(client.id)),
      );
      final byId = <String, FarmSummary>{};
      for (final batch in batches) {
        for (final farm in batch) {
          byId[farm.id] = farm;
        }
      }
      farmList.addAll(byId.values);
    } catch (_) {
      // Nome da fazenda é apoio. O talhão continua com o próprio nome.
    }
  }

  return buildPainelSnapshot(
    window: window,
    occurrences: occurrenceList,
    fields: fieldList,
    farms: farmList,
    visits: visitList,
    occurrenceError: occurrenceError,
    fieldError: fieldError,
    visitError: visitError,
  );
}
