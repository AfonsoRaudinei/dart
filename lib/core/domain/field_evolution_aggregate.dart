// Agregação pura da série de evolução do talhão. ADR-084.
//
// Lê DTOs dos contratos; não grava, não chama rede. Sem dado = null:
// nada é interpolado nem preenchido.

import '../contracts/i_farm_lookup.dart';
import '../contracts/i_field_lookup.dart';
import '../contracts/i_occurrence_read.dart';
import '../contracts/i_ndvi_series_lookup.dart';
import 'field_evolution_series.dart';
import 'occurrence_pressure.dart';
import 'soy_phenology.dart';

/// Uma série por talhão com algum registro no [period], por nome.
///
/// Ocorrência sem `fieldId` conhecido em [fields] fica de fora — quem chama
/// liga pelo pino antes, se quiser (ADR-077). NDVI vem de [ndviByField].
List<FieldEvolutionSeries> buildFieldEvolutionSeries({
  required EvolutionPeriod period,
  required List<OccurrenceSummary> occurrences,
  required List<FieldSummary> fields,
  List<FarmSummary> farms = const [],
  Map<String, List<NdviPointSummary>> ndviByField = const {},
}) {
  final farmNames = {for (final farm in farms) farm.id: farm.name};
  final byField = <String, List<OccurrenceSummary>>{};
  for (final occurrence in occurrences) {
    final at = occurrence.registradaEm;
    if (at == null || !period.contains(at)) continue;
    final fieldId = occurrence.fieldId?.trim() ?? '';
    if (fieldId.isEmpty) continue;
    byField.putIfAbsent(fieldId, () => []).add(occurrence);
  }

  final series = <FieldEvolutionSeries>[];
  for (final field in fields) {
    final fieldOccurrences = byField[field.id] ?? const <OccurrenceSummary>[];
    final ndvi = [
      for (final point in ndviByField[field.id] ?? const <NdviPointSummary>[])
        if (period.contains(point.imageDate)) point,
    ];
    if (fieldOccurrences.isEmpty && ndvi.isEmpty) continue;
    final farmName = farmNames[field.farmId]?.trim();
    series.add(
      FieldEvolutionSeries(
        fieldId: field.id,
        fieldName: field.name,
        farmName: farmName == null || farmName.isEmpty ? null : farmName,
        crop: field.crop,
        plantio: field.dataPlantio,
        emergencia: field.dataEmergencia,
        cicloDias: field.cicloDias,
        period: period,
        points: _points(field, fieldOccurrences, ndvi),
        pins: _pins(fieldOccurrences),
      ),
    );
  }
  series.sort(
    (a, b) => a.fieldName.toLowerCase().compareTo(b.fieldName.toLowerCase()),
  );
  return series;
}

/// Semanas (segunda a domingo) que cobrem o período da série, em ordem.
/// Semana sem ocorrência entra com contagem zero.
List<EvolutionWeek> weeklyPressure(FieldEvolutionSeries series) {
  final counts = <DateTime, Map<PestKind, int>>{};
  final levels = <DateTime, Map<PestKind, int>>{};
  for (final point in series.points) {
    final week = evolutionWeekStart(point.day);
    final weekCounts = counts.putIfAbsent(week, () => {});
    point.pestCounts.forEach((kind, value) {
      weekCounts[kind] = (weekCounts[kind] ?? 0) + value;
    });
    final weekLevels = levels.putIfAbsent(week, () => {});
    point.pressure.forEach((kind, value) {
      final current = weekLevels[kind];
      if (current == null || value > current) weekLevels[kind] = value;
    });
  }

  final weeks = <EvolutionWeek>[];
  var cursor = evolutionWeekStart(series.period.start);
  final last = evolutionWeekStart(series.period.end);
  while (!cursor.isAfter(last)) {
    weeks.add(
      EvolutionWeek(
        weekStart: cursor,
        counts: Map.unmodifiable(counts[cursor] ?? const {}),
        maxLevel: Map.unmodifiable(levels[cursor] ?? const {}),
      ),
    );
    cursor = DateTime(cursor.year, cursor.month, cursor.day + 7);
  }
  return weeks;
}

/// Segunda-feira da semana do [day] (dia local).
DateTime evolutionWeekStart(DateTime day) {
  final local = evolutionDay(day);
  return DateTime(local.year, local.month, local.day - (local.weekday - 1));
}

List<EvolutionPoint> _points(
  FieldSummary field,
  List<OccurrenceSummary> occurrences,
  List<NdviPointSummary> ndvi,
) {
  final days = <DateTime, _DayAcc>{};
  for (final occurrence in occurrences) {
    final day = evolutionDay(occurrence.registradaEm!);
    days.putIfAbsent(day, _DayAcc.new).add(occurrence);
  }
  for (final point in ndvi) {
    final day = evolutionDay(point.imageDate);
    final acc = days.putIfAbsent(day, _DayAcc.new);
    // Um índice por dia no cache; se vier repetido, fica a média maior.
    final current = acc.ndviMean;
    if (current == null || point.ndviMean > current) {
      acc.ndviMean = point.ndviMean;
    }
  }

  final soy = isSoyCrop(field.crop);
  final emergence = field.dataEmergencia == null
      ? null
      : evolutionDay(field.dataEmergencia!);
  final ordered = days.keys.toList()..sort();
  return [
    for (final day in ordered)
      _point(day, days[day]!, soy: soy, crop: field.crop, emergence: emergence),
  ];
}

EvolutionPoint _point(
  DateTime day,
  _DayAcc acc, {
  required bool soy,
  required String? crop,
  required DateTime? emergence,
}) {
  final stage = acc.stageLabel;
  final dae = soyCalendarAgeDays(emergence, day);
  final expected = soy ? suggestedEstadioForDae(dae: dae, cultura: crop) : null;
  return EvolutionPoint(
    day: day,
    stageLabel: stage,
    stageOrder: soy ? soyEstadioIndexOf(stage) : null,
    dae: dae,
    expectedStageCode: expected?.code,
    expectedStageOrder: expected == null ? null : kEstadios.indexOf(expected),
    pressure: Map.unmodifiable(acc.pressure),
    pestCounts: Map.unmodifiable(acc.pestCounts),
    ndviMean: acc.ndviMean,
    occurrenceIds: List.unmodifiable(acc.ids),
  );
}

List<PinTrack> _pins(List<OccurrenceSummary> occurrences) {
  final groups = <String, List<OccurrenceSummary>>{};
  for (final occurrence in occurrences) {
    final raw = occurrence.groupId?.trim() ?? '';
    final groupId = raw.isEmpty ? occurrence.id : raw;
    groups.putIfAbsent(groupId, () => []).add(occurrence);
  }
  final tracks = <PinTrack>[];
  for (final entry in groups.entries) {
    if (entry.value.length < 2) continue;
    final sorted = [...entry.value]
      ..sort((a, b) => a.registradaEm!.compareTo(b.registradaEm!));
    PestKind? kind;
    for (final occurrence in sorted.reversed) {
      kind = occurrencePestKind(occurrence);
      if (kind != null) break;
    }
    tracks.add(
      PinTrack(
        groupId: entry.key,
        kind: kind,
        levels: List.unmodifiable([
          for (final occurrence in sorted)
            PinLevel(
              at: occurrence.registradaEm!,
              level: pressureLevel(occurrence),
            ),
        ]),
      ),
    );
  }
  tracks.sort((a, b) => a.levels.first.at.compareTo(b.levels.first.at));
  return tracks;
}

class _DayAcc {
  final List<String> ids = [];
  final Map<PestKind, int> pressure = {};
  final Map<PestKind, int> pestCounts = {};
  String? stageLabel;
  DateTime? _stageAt;
  double? ndviMean;

  void add(OccurrenceSummary occurrence) {
    ids.add(occurrence.id);
    final at = occurrence.registradaEm!;
    final stage = occurrence.estadioFenologico?.trim() ?? '';
    if (stage.isNotEmpty && (_stageAt == null || at.isAfter(_stageAt!))) {
      stageLabel = stage;
      _stageAt = at;
    }
    final kind = occurrencePestKind(occurrence);
    if (kind == null) return;
    pestCounts[kind] = (pestCounts[kind] ?? 0) + 1;
    final level = pressureLevel(occurrence);
    if (level == null) return;
    final current = pressure[kind];
    if (current == null || level > current) pressure[kind] = level;
  }
}

/// Soma as semanas de todos os talhões (mesmo período, mesma grade).
List<EvolutionWeek> mergeEvolutionWeeks(List<List<EvolutionWeek>> perField) {
  final byWeek =
      <DateTime, ({Map<PestKind, int> counts, Map<PestKind, int> levels})>{};
  final order = <DateTime>[];
  for (final weeks in perField) {
    for (final week in weeks) {
      final acc = byWeek.putIfAbsent(week.weekStart, () {
        order.add(week.weekStart);
        return (counts: <PestKind, int>{}, levels: <PestKind, int>{});
      });
      week.counts.forEach((kind, value) {
        acc.counts[kind] = (acc.counts[kind] ?? 0) + value;
      });
      week.maxLevel.forEach((kind, value) {
        final current = acc.levels[kind];
        if (current == null || value > current) acc.levels[kind] = value;
      });
    }
  }
  order.sort();
  return [
    for (final start in order)
      EvolutionWeek(
        weekStart: start,
        counts: Map.unmodifiable(byWeek[start]!.counts),
        maxLevel: Map.unmodifiable(byWeek[start]!.levels),
      ),
  ];
}

/// Ocorrências de praga por tipo no período (com ou sem talhão).
Map<PestKind, int> pestTotalsInPeriod(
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
