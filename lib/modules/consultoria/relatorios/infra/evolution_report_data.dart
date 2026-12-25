import '../../../../core/contracts/i_farm_lookup.dart';
import '../../../../core/contracts/i_field_lookup.dart';
import '../../../../core/contracts/i_ndvi_series_lookup.dart';
import '../../../../core/contracts/i_occurrence_read.dart';
import '../../../../core/domain/client_field_scope.dart';
import '../../../../core/domain/field_evolution_aggregate.dart';
import '../../../../core/domain/field_evolution_series.dart';
import '../../../../core/domain/occurrence_pressure.dart';

/// Capítulo de evolução no relatório combinado (ADR-084).
///
/// A chave salva guarda **talhão + período**; o gráfico é recalculado ao
/// abrir. `evolucao:<talhão>:<yyyy-MM-dd>:<yyyy-MM-dd>` para um talhão e
/// `pressao:<cliente>:<yyyy-MM-dd>:<yyyy-MM-dd>` para a pressão do cliente.
enum EvolutionChapterKind {
  field('evolucao'),
  pressure('pressao');

  const EvolutionChapterKind(this.prefix);

  final String prefix;
}

class EvolutionChapterKey {
  const EvolutionChapterKey({
    required this.kind,
    required this.targetId,
    required this.period,
  });

  final EvolutionChapterKind kind;

  /// Talhão (`field`) ou cliente (`pressure`).
  final String targetId;
  final EvolutionPeriod period;

  String get value =>
      '${kind.prefix}:$targetId:${_iso(period.start)}:${_iso(period.end)}';

  /// Lê uma chave salva. Qualquer outra coisa → null.
  static EvolutionChapterKey? parse(String raw) {
    final parts = raw.split(':');
    if (parts.length < 4) return null;
    EvolutionChapterKind? kind;
    for (final candidate in EvolutionChapterKind.values) {
      if (candidate.prefix == parts.first) kind = candidate;
    }
    if (kind == null) return null;
    final end = _parseDay(parts.last);
    final start = _parseDay(parts[parts.length - 2]);
    final target = parts.sublist(1, parts.length - 2).join(':').trim();
    if (start == null || end == null || target.isEmpty) return null;
    if (end.isBefore(start)) return null;
    return EvolutionChapterKey(
      kind: kind,
      targetId: target,
      period: EvolutionPeriod(start: start, end: end),
    );
  }

  static bool isEvolutionKey(String raw) => parse(raw) != null;

  static String _iso(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDay(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
    if (match == null) return null;
    final day = DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
    if (_iso(day) != raw.trim()) return null;
    return day;
  }
}

/// Evolução do cliente num período, para os capítulos do relatório.
class EvolutionReportData {
  const EvolutionReportData({
    required this.period,
    required this.series,
    this.currentTotals = const {},
    this.previousTotals = const {},
  });

  final EvolutionPeriod period;
  final List<FieldEvolutionSeries> series;
  final Map<PestKind, int> currentTotals;
  final Map<PestKind, int> previousTotals;

  FieldEvolutionSeries? seriesFor(String fieldId) {
    for (final item in series) {
      if (item.fieldId == fieldId) return item;
    }
    return null;
  }
}

/// Talhões lidos ao mesmo tempo no cache NDVI.
const int kEvolutionReportNdviConcurrency = 3;

/// Lê os contratos e monta a evolução — a mesma regra do Resumo da lavoura
/// (`core/domain`). Só lê: NDVI vem do cache local; falha nele não derruba
/// a série. [onlyFieldId] limita o NDVI a um talhão.
Future<EvolutionReportData> loadEvolutionReportData({
  required IOccurrenceRead occurrences,
  required IFieldLookup fields,
  required IFarmLookup farms,
  required String clientId,
  required EvolutionPeriod period,
  INdviSeriesLookup? ndvi,
  String? onlyFieldId,
}) async {
  final occurrenceList = {
    for (final occurrence in await occurrences.getByClientId(clientId))
      occurrence.id: occurrence,
  }.values.toList();

  final farmList = <FarmSummary>[];
  try {
    farmList.addAll(await farms.getFarmsByClient(clientId));
  } catch (_) {
    // Sem fazendas, o talhão ainda entra pelo cliente ou pela ocorrência.
  }

  final fieldList = clientScopedFields(
    clientId: clientId,
    fields: await fields.listAll(),
    farms: farmList,
    occurrences: occurrenceList,
  );
  final linked = linkOccurrencesByPin(occurrenceList, fieldList);
  final scope = onlyFieldId == null
      ? fieldList
      : [
          for (final field in fieldList)
            if (field.id == onlyFieldId) field,
        ];

  final ndviByField = <String, List<NdviPointSummary>>{};
  if (ndvi != null && scope.isNotEmpty) {
    final pending = [for (final field in scope) field.id];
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
          // Talhão sem cache legível segue só com as ocorrências.
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < kEvolutionReportNdviConcurrency; i++) worker(),
    ]);
  }

  return EvolutionReportData(
    period: period,
    series: buildFieldEvolutionSeries(
      period: period,
      occurrences: linked,
      fields: scope,
      farms: farmList,
      ndviByField: ndviByField,
    ),
    currentTotals: pestTotalsInPeriod(linked, period),
    previousTotals: pestTotalsInPeriod(linked, period.previous()),
  );
}
