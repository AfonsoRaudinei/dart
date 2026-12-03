import 'dart:convert';

import '../../../core/contracts/i_farm_lookup.dart';
import '../../../core/contracts/i_field_lookup.dart';
import '../../../core/contracts/i_occurrence_read.dart';
import '../../../core/contracts/i_visit_session_lookup.dart';
import '../../../core/domain/map_basemap_labels.dart';
import '../../../core/domain/map_models.dart';
import 'painel_models.dart';

const _pestOrder = [PestKind.doenca, PestKind.insetos, PestKind.daninhas];

const _severityKeys = {'incidencia', 'severidade'};

/// Rótulos dos `activityType` que a visita já grava com o nome do enum da agenda.
const _visitLabels = {
  'visitaTecnica': 'Visita técnica',
  'aplicacao': 'Aplicação',
  'consultoria': 'Consultoria',
  'colheita': 'Colheita',
  'manutencao': 'Manutenção',
  'reuniao': 'Reunião',
  'lembrete': 'Lembrete',
  'personalizado': 'Personalizado',
};

PainelSnapshot buildPainelSnapshot({
  required PainelWindow window,
  required List<OccurrenceSummary>? occurrences,
  required List<FieldSummary>? fields,
  required List<FarmSummary> farms,
  required List<VisitSessionSummary>? visits,
  Object? occurrenceError,
  Object? fieldError,
  Object? visitError,
}) {
  final farmNames = {for (final farm in farms) farm.id: farm.name};
  final fieldById = fields == null
      ? const <String, FieldSummary>{}
      : {for (final field in fields) field.id: field};

  final pests = occurrences == null
      ? const <PestCount>[]
      : _pests(occurrences, window);
  final stages = occurrences == null
      ? const <StageCount>[]
      : _stages(occurrences, window);

  final visitsInWindow = visits == null
      ? const <VisitSessionSummary>[]
      : visits.where((visit) => _visitCounts(visit, window)).toList();
  final visitCounts = visits == null
      ? const <VisitCount>[]
      : _visitCountsByLabel(visitsInWindow);

  final visitedIds = {
    for (final visit in visitsInWindow)
      if (visit.areaId != null && visit.areaId!.trim().isNotEmpty)
        visit.areaId!.trim(),
  };

  final damage = occurrences == null || fields == null
      ? const <FieldRow>[]
      : _damage(occurrences, window, fieldById, farmNames);
  final unvisited = fields == null || visits == null
      ? const <FieldRow>[]
      : _unvisited(fields, visitedIds, farmNames);

  return PainelSnapshot(
    window: window,
    pests: pests,
    stages: stages,
    visits: visitCounts,
    visitsEmCampo: visitsInWindow.where((visit) => visit.isActive).length,
    visitsEncerradas: visitsInWindow.where((visit) => !visit.isActive).length,
    comDano: damage,
    semVisita: unvisited,
    talhoes: fields?.length ?? 0,
    camadas: [
      for (final layer in LayerType.values)
        BasemapRow(layer: layer, label: shortBasemapLayerLabel(layer)),
    ],
    occurrenceError: occurrenceError,
    fieldError: fieldError,
    visitError: visitError,
  );
}

List<PestCount> _pests(
  List<OccurrenceSummary> occurrences,
  PainelWindow window,
) {
  final totals = {for (final kind in _pestOrder) kind: _PestBucket()};
  for (final occurrence in occurrences) {
    if (!_occurrenceCounts(occurrence, window)) continue;
    final kind =
        pestKindOf(occurrence.type) ?? pestKindOf(occurrence.categoria);
    if (kind == null) continue;
    final bucket = totals[kind]!;
    bucket.total++;
    final slider = maxSeveritySlider(occurrence.metricasJson);
    switch (slider) {
      case 1:
        bucket.baixo++;
      case 2:
        bucket.medio++;
      case 3:
        bucket.alto++;
      default:
        bucket.semNivel++;
    }
  }

  final present = [
    for (final kind in _pestOrder)
      if (totals[kind]!.total > 0) MapEntry(kind, totals[kind]!),
  ];
  if (present.isEmpty) return const [];
  final maxTotal = present
      .map((entry) => entry.value.total)
      .reduce((a, b) => a > b ? a : b);
  return [
    for (final entry in present)
      PestCount(
        kind: entry.key,
        total: entry.value.total,
        baixo: entry.value.baixo,
        medio: entry.value.medio,
        alto: entry.value.alto,
        semNivel: entry.value.semNivel,
        share: entry.value.total / maxTotal,
      ),
  ];
}

List<StageCount> _stages(
  List<OccurrenceSummary> occurrences,
  PainelWindow window,
) {
  final counts = <String, int>{};
  for (final occurrence in occurrences) {
    if (!_occurrenceCounts(occurrence, window)) continue;
    final stage = occurrence.estadioFenologico?.trim() ?? '';
    if (stage.isEmpty) continue;
    counts[stage] = (counts[stage] ?? 0) + 1;
  }
  final rows =
      [
        for (final entry in counts.entries)
          StageCount(label: entry.key, total: entry.value),
      ]..sort((a, b) {
        final byTotal = b.total.compareTo(a.total);
        if (byTotal != 0) return byTotal;
        return a.label.compareTo(b.label);
      });
  return rows;
}

List<VisitCount> _visitCountsByLabel(List<VisitSessionSummary> visits) {
  final buckets = <String, _VisitBucket>{};
  for (final visit in visits) {
    final label = visitActivityLabel(visit.activityType);
    final bucket = buckets.putIfAbsent(label, _VisitBucket.new);
    bucket.total++;
    if (visit.isActive) {
      bucket.emCampo++;
    } else {
      bucket.encerradas++;
    }
  }
  final rows =
      [
        for (final entry in buckets.entries)
          VisitCount(
            label: entry.key,
            total: entry.value.total,
            emCampo: entry.value.emCampo,
            encerradas: entry.value.encerradas,
          ),
      ]..sort((a, b) {
        final byTotal = b.total.compareTo(a.total);
        if (byTotal != 0) return byTotal;
        return a.label.compareTo(b.label);
      });
  return rows;
}

List<FieldRow> _damage(
  List<OccurrenceSummary> occurrences,
  PainelWindow window,
  Map<String, FieldSummary> fieldById,
  Map<String, String> farmNames,
) {
  final best = <String, _DamageAcc>{};
  for (final occurrence in occurrences) {
    if (!_occurrenceCounts(occurrence, window)) continue;
    final kind =
        pestKindOf(occurrence.type) ?? pestKindOf(occurrence.categoria);
    if (kind == null) continue;
    final slider = maxSeveritySlider(occurrence.metricasJson);
    if (slider == null || slider < 1) continue;
    final fieldId = occurrence.fieldId?.trim() ?? '';
    if (fieldId.isEmpty || !fieldById.containsKey(fieldId)) continue;
    final current = best[fieldId];
    if (current == null ||
        slider > current.slider ||
        (slider == current.slider && kind.index < current.kind.index)) {
      best[fieldId] = _DamageAcc(slider: slider, kind: kind);
    }
  }

  final rows = [
    for (final entry in best.entries)
      _fieldRow(
        fieldById[entry.key]!,
        farmNames,
        detail:
            '${damageLevelLabel(damageLevelOf(entry.value.slider))} · ${_kindLabel(entry.value.kind)}',
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return rows;
}

List<FieldRow> _unvisited(
  List<FieldSummary> fields,
  Set<String> visitedIds,
  Map<String, String> farmNames,
) {
  final rows = [
    for (final field in fields)
      if (!visitedIds.contains(field.id)) _fieldRow(field, farmNames),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return rows;
}

FieldRow _fieldRow(
  FieldSummary field,
  Map<String, String> farmNames, {
  String? detail,
}) {
  final farmName = farmNames[field.farmId]?.trim();
  return FieldRow(
    id: field.id,
    name: field.name,
    farmName: farmName == null || farmName.isEmpty ? null : farmName,
    detail: detail,
    focus: focusFromBbox(field.bbox),
  );
}

bool _occurrenceCounts(OccurrenceSummary occurrence, PainelWindow window) {
  final at = occurrence.registradaEm;
  if (at == null) return false;
  return window.contains(at);
}

bool _visitCounts(VisitSessionSummary visit, PainelWindow window) {
  if (visit.isActive) return true;
  if (window.contains(visit.startTime)) return true;
  final end = visit.endTime;
  return end != null && window.contains(end);
}

/// Categoria de praga. Valor desconhecido fica de fora — não vira doença.
PestKind? pestKindOf(String? raw) {
  final key = _normalize(raw);
  if (key == null) return null;
  return switch (key) {
    'doenca' => PestKind.doenca,
    'insetos' || 'pragas' => PestKind.insetos,
    'daninhas' || 'ervas daninhas' => PestKind.daninhas,
    _ => null,
  };
}

String visitActivityLabel(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return 'Visita';
  return _visitLabels[trimmed] ?? trimmed;
}

/// Maior incidência/severidade (1–3) em [metricasJson]. Ausente ou zero → null.
int? maxSeveritySlider(String? metricasJson) {
  if (metricasJson == null || metricasJson.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(metricasJson);
    if (decoded is! Map) return null;
    var max = 0;
    for (final category in decoded.values) {
      if (category is! Map) continue;
      for (final entry in category.entries) {
        if (!_severityKeys.contains(entry.key.toString())) continue;
        final value = entry.value;
        if (value is! num) continue;
        final clamped = value.round().clamp(0, 3);
        if (clamped > max) max = clamped;
      }
    }
    return max > 0 ? max : null;
  } catch (_) {
    return null;
  }
}

DamageLevel damageLevelOf(int slider) {
  return switch (slider.clamp(1, 3)) {
    1 => DamageLevel.baixo,
    2 => DamageLevel.medio,
    _ => DamageLevel.alto,
  };
}

String _kindLabel(PestKind kind) {
  return switch (kind) {
    PestKind.doenca => 'Doença',
    PestKind.insetos => 'Insetos',
    PestKind.daninhas => 'Ervas daninhas',
  };
}

String damageLevelLabel(DamageLevel level) {
  return switch (level) {
    DamageLevel.baixo => 'Baixo',
    DamageLevel.medio => 'Médio',
    DamageLevel.alto => 'Alto',
  };
}

FieldFocus? focusFromBbox(List<double>? bbox) {
  if (bbox == null || bbox.length != 4) return null;
  final minLon = bbox[0];
  final minLat = bbox[1];
  final maxLon = bbox[2];
  final maxLat = bbox[3];
  if (!minLon.isFinite ||
      !minLat.isFinite ||
      !maxLon.isFinite ||
      !maxLat.isFinite) {
    return null;
  }
  final lat = (minLat + maxLat) / 2;
  final lng = (minLon + maxLon) / 2;
  if (!lat.isFinite || !lng.isFinite) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  if (lat == 0 && lng == 0) return null;
  return FieldFocus(lat: lat, lng: lng);
}

String? _normalize(String? raw) {
  final trimmed = raw?.trim().toLowerCase() ?? '';
  if (trimmed.isEmpty) return null;
  return trimmed
      .replaceAll('ç', 'c')
      .replaceAll('ã', 'a')
      .replaceAll('á', 'a')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('é', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ô', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('_', ' ');
}

class _PestBucket {
  int total = 0;
  int baixo = 0;
  int medio = 0;
  int alto = 0;
  int semNivel = 0;
}

class _VisitBucket {
  int total = 0;
  int emCampo = 0;
  int encerradas = 0;
}

class _DamageAcc {
  _DamageAcc({required this.slider, required this.kind});

  final int slider;
  final PestKind kind;
}
