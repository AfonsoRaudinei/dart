// Pressão de pragas lida da ocorrência. Puro, sem I/O.
//
// Usado pelo Resumo da lavoura (dashboard) e pela série de evolução que os
// Relatórios desenham (ADR-084). Veio de `dashboard/analytics/painel_aggregate`
// sem mudança de comportamento.

import 'dart:convert';

import '../contracts/i_occurrence_read.dart';

enum PestKind { doenca, insetos, daninhas }

const List<PestKind> kPestKindOrder = [
  PestKind.doenca,
  PestKind.insetos,
  PestKind.daninhas,
];

const _severityKeys = {'incidencia', 'severidade'};

String pestKindLabel(PestKind kind) => switch (kind) {
  PestKind.doenca => 'Doença',
  PestKind.insetos => 'Insetos',
  PestKind.daninhas => 'Ervas daninhas',
};

/// Categoria de praga. Valor desconhecido fica de fora — não vira doença.
PestKind? pestKindOf(String? raw) {
  final key = normalizeAgroText(raw);
  if (key == null) return null;
  return switch (key) {
    'doenca' => PestKind.doenca,
    'insetos' || 'pragas' => PestKind.insetos,
    'daninhas' || 'ervas daninhas' => PestKind.daninhas,
    _ => null,
  };
}

/// Tipo da ocorrência pelo `type`, depois pela `categoria`.
PestKind? occurrencePestKind(OccurrenceSummary occurrence) {
  return pestKindOf(occurrence.type) ?? pestKindOf(occurrence.categoria);
}

/// Nível já gravado em [OccurrenceSummary.severity]. Vazio cai no slider.
int? levelFromSeverityText(String? severity) {
  final key = normalizeAgroText(severity);
  if (key == null) return null;
  return switch (key) {
    'baixo' || 'low' || '1' => 1,
    'medio' || 'medium' || '2' => 2,
    'alto' || 'high' || '3' => 3,
    _ => null,
  };
}

/// Nível 1–3 da ocorrência: severidade gravada, senão maior slider.
int? pressureLevel(OccurrenceSummary occurrence) {
  return levelFromSeverityText(occurrence.severity) ??
      maxSeveritySlider(occurrence.metricasJson);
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

/// Minúsculas, sem acento, `_` vira espaço. Vazio → null.
String? normalizeAgroText(String? raw) {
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
