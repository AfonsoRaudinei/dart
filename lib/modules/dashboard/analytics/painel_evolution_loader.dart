import '../../../core/contracts/i_client_lookup.dart';
import '../../../core/contracts/i_farm_lookup.dart';
import '../../../core/contracts/i_field_lookup.dart';
import '../../../core/contracts/i_ndvi_series_lookup.dart';
import '../../../core/contracts/i_occurrence_read.dart';
import '../../../core/domain/field_evolution_aggregate.dart';
import '../../../core/domain/field_evolution_series.dart';
import '../../../core/domain/occurrence_pressure.dart';
import 'painel_aggregate.dart';
import 'painel_evolution.dart';
import 'painel_loader.dart';

/// Talhões lidos ao mesmo tempo no cache NDVI.
const int kPainelSeriesConcurrency = 3;

/// Lê os contratos e monta a evolução do cliente. Não grava nada.
///
/// NDVI vem só do cache local ([INdviSeriesLookup]); sem ele, a série segue
/// com as ocorrências.
Future<PainelEvolution> loadPainelEvolution({
  required IClientLookup clients,
  required IOccurrenceRead occurrences,
  required IFieldLookup fields,
  required IFarmLookup farms,
  required String clientId,
  required PainelPeriodOption option,
  required DateTime now,
  INdviSeriesLookup? ndvi,
}) async {
  final fallback = EvolutionPeriod.lastDays(
    PainelPeriodOption.d30.days!,
    end: now,
  );

  ClientSummary? selected;
  try {
    for (final client in await clients.listAtivos()) {
      if (client.id == clientId) {
        selected = client;
        break;
      }
    }
  } catch (error) {
    return PainelEvolution(
      option: PainelPeriodOption.d30,
      period: fallback,
      series: const [],
      occurrenceError: error,
    );
  }
  if (selected == null) {
    return PainelEvolution(
      option: PainelPeriodOption.d30,
      period: fallback,
      series: const [],
    );
  }

  List<OccurrenceSummary> occurrenceList = const [];
  Object? occurrenceError;
  try {
    occurrenceList = {
      for (final occurrence in await occurrences.getByClientId(selected.id))
        occurrence.id: occurrence,
    }.values.toList();
  } catch (error) {
    occurrenceError = error;
  }

  final farmList = <FarmSummary>[];
  try {
    farmList.addAll(await farms.getFarmsByClient(selected.id));
  } catch (_) {
    // Sem fazendas, o talhão ainda entra pelo cliente ou pela ocorrência.
  }

  List<FieldSummary> fieldList = const [];
  Object? fieldError;
  try {
    fieldList = painelClientFields(
      clientId: selected.id,
      fields: await fields.listAll(),
      farms: farmList,
      occurrences: occurrenceList,
    );
    occurrenceList = painelLinkByPin(occurrenceList, fieldList);
  } catch (error) {
    fieldError = error;
  }

  final safraStart = _safraStart(fieldList, now);
  final usedOption = option == PainelPeriodOption.safra && safraStart == null
      ? PainelPeriodOption.d30
      : option;
  final period = usedOption == PainelPeriodOption.safra
      ? EvolutionPeriod(start: safraStart!, end: now)
      : EvolutionPeriod.lastDays(usedOption.days!, end: now);

  var ndviUnavailable = ndvi == null;
  final ndviByField = <String, List<NdviPointSummary>>{};
  if (ndvi != null && fieldList.isNotEmpty) {
    final pending = [for (final field in fieldList) field.id];
    Future<void> worker() async {
      while (pending.isNotEmpty) {
        final fieldId = pending.removeAt(0);
        try {
          final points = await ndvi.getSeries(
            fieldId,
            from: period.start,
            to: period.end,
          );
          if (points.isNotEmpty) ndviByField[fieldId] = points;
        } catch (_) {
          // Um talhão sem cache legível não apaga a série dos outros.
          ndviUnavailable = true;
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < kPainelSeriesConcurrency; i++) worker(),
    ]);
  }

  return PainelEvolution(
    option: usedOption,
    period: period,
    series: buildFieldEvolutionSeries(
      period: period,
      occurrences: occurrenceList,
      fields: fieldList,
      farms: farmList,
      ndviByField: ndviByField,
    ),
    focusByField: {
      for (final field in fieldList)
        if (focusFromBbox(field.bbox) case final focus?) field.id: focus,
    },
    safraStart: safraStart,
    currentTotals: painelPestTotals(occurrenceList, period),
    previousTotals: painelPestTotals(occurrenceList, period.previous()),
    ndviUnavailable: ndviUnavailable,
    occurrenceError: occurrenceError,
    fieldError: fieldError,
  );
}

/// Ocorrências de praga por tipo no período (com ou sem talhão).
Map<PestKind, int> painelPestTotals(
  List<OccurrenceSummary> occurrences,
  EvolutionPeriod period,
) {
  final totals = <PestKind, int>{};
  for (final occurrence in occurrences) {
    final at = occurrence.registradaEm;
    if (at == null || !period.contains(at)) continue;
    final kind = occurrencePestKind(occurrence);
    if (kind == null) continue;
    totals[kind] = (totals[kind] ?? 0) + 1;
  }
  return totals;
}

/// Plantio mais antigo até hoje. Futuro ou ausente não conta.
DateTime? _safraStart(List<FieldSummary> fields, DateTime now) {
  final today = evolutionDay(now);
  DateTime? earliest;
  for (final field in fields) {
    final plantio = field.dataPlantio;
    if (plantio == null) continue;
    final day = evolutionDay(plantio);
    if (day.isAfter(today)) continue;
    if (earliest == null || day.isBefore(earliest)) earliest = day;
  }
  return earliest;
}
