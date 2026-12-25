// Série de evolução do talhão. ADR-084.
//
// Tipos puros: sem Flutter, sem I/O. Calculada na hora pelo Resumo da lavoura
// e pelos Relatórios; nunca persistida nem sincronizada.

import 'occurrence_pressure.dart';

/// Dia local, sem hora.
DateTime evolutionDay(DateTime instant) {
  final local = instant.isUtc ? instant.toLocal() : instant;
  return DateTime(local.year, local.month, local.day);
}

/// Cultura vazia conta como soja (mesma regra de `suggestedEstadioForDae`).
bool isSoyCrop(String? crop) {
  final value = crop?.trim().toLowerCase() ?? '';
  return value.isEmpty || value.contains('soja');
}

/// Período fechado nos dois lados, contado em dias locais.
class EvolutionPeriod {
  EvolutionPeriod({required DateTime start, required DateTime end})
    : start = evolutionDay(start),
      end = evolutionDay(end) {
    if (this.end.isBefore(this.start)) {
      throw ArgumentError('Período com fim antes do início.');
    }
  }

  /// Os últimos [days] dias terminando em [end] (inclusive).
  factory EvolutionPeriod.lastDays(int days, {required DateTime end}) {
    if (days < 1) throw ArgumentError.value(days, 'days');
    final last = evolutionDay(end);
    return EvolutionPeriod(
      start: DateTime(last.year, last.month, last.day - (days - 1)),
      end: last,
    );
  }

  final DateTime start;
  final DateTime end;

  int get lengthDays =>
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;

  bool contains(DateTime instant) {
    final day = evolutionDay(instant);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  /// Período do mesmo tamanho imediatamente antes deste (para tendência).
  EvolutionPeriod previous() {
    final end = DateTime(start.year, start.month, start.day - 1);
    return EvolutionPeriod.lastDays(lengthDays, end: end);
  }
}

/// Um dia do talhão com algum registro (ocorrência ou imagem NDVI).
class EvolutionPoint {
  const EvolutionPoint({
    required this.day,
    this.stageLabel,
    this.stageOrder,
    this.dae,
    this.expectedStageCode,
    this.expectedStageOrder,
    this.pressure = const {},
    this.pestCounts = const {},
    this.ndviMean,
    this.occurrenceIds = const [],
  });

  final DateTime day;

  /// Estádio como gravado na ocorrência mais recente do dia.
  final String? stageLabel;

  /// Posição em `kEstadios`. Null quando não casa ou não é soja.
  final int? stageOrder;

  /// Dias após a emergência. Null sem emergência ou antes dela.
  final int? dae;

  /// Estádio esperado pelo DAE (`suggestedEstadioForDae`).
  final String? expectedStageCode;
  final int? expectedStageOrder;

  /// Maior nível (1–3) do dia por tipo. Só tipos com nível conhecido.
  final Map<PestKind, int> pressure;

  /// Quantas ocorrências de cada tipo no dia, com ou sem nível.
  final Map<PestKind, int> pestCounts;

  final double? ndviMean;
  final List<String> occurrenceIds;

  bool get hasOccurrence => occurrenceIds.isNotEmpty;
}

class PinLevel {
  const PinLevel({required this.at, this.level});

  final DateTime at;

  /// Nível 1–3; null quando o registro não tem nível.
  final int? level;
}

/// Registros do mesmo pino (`groupId`) em ordem de data. Só com 2 ou mais.
class PinTrack {
  const PinTrack({required this.groupId, required this.levels, this.kind});

  final String groupId;
  final PestKind? kind;
  final List<PinLevel> levels;
}

class FieldEvolutionSeries {
  const FieldEvolutionSeries({
    required this.fieldId,
    required this.fieldName,
    required this.period,
    required this.points,
    this.farmName,
    this.crop,
    this.plantio,
    this.emergencia,
    this.cicloDias,
    this.pins = const [],
  });

  final String fieldId;
  final String fieldName;
  final String? farmName;
  final String? crop;
  final DateTime? plantio;
  final DateTime? emergencia;
  final int? cicloDias;
  final EvolutionPeriod period;

  /// Ordenado por dia, um ponto por dia.
  final List<EvolutionPoint> points;
  final List<PinTrack> pins;

  bool get isSoy => isSoyCrop(crop);

  bool get hasNdvi => points.any((point) => point.ndviMean != null);
}

/// Semana (segunda a domingo) da série, para barras e mapa de calor.
class EvolutionWeek {
  const EvolutionWeek({
    required this.weekStart,
    this.counts = const {},
    this.maxLevel = const {},
  });

  /// Segunda-feira da semana.
  final DateTime weekStart;

  /// Ocorrências por tipo na semana (zero quando não houve registro).
  final Map<PestKind, int> counts;

  /// Maior nível por tipo na semana; ausente sem nível conhecido.
  final Map<PestKind, int> maxLevel;

  int get total => counts.values.fold(0, (sum, value) => sum + value);

  int? get worstLevel {
    if (maxLevel.isEmpty) return null;
    return maxLevel.values.reduce((a, b) => a > b ? a : b);
  }
}
