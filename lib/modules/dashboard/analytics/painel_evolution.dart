import '../../../core/domain/field_evolution_series.dart';
import 'painel_models.dart';

/// Período escolhido nos gráficos de evolução. Não é persistido.
enum PainelPeriodOption {
  d7(7, '7 dias'),
  d30(30, '30 dias'),
  d90(90, '90 dias'),
  safra(null, 'Safra');

  const PainelPeriodOption(this.days, this.label);

  /// Dias da janela; null na safra (começa no plantio).
  final int? days;
  final String label;
}

/// Evolução do cliente no período. Calculada na hora; não é fonte de verdade.
class PainelEvolution {
  const PainelEvolution({
    required this.option,
    required this.period,
    required this.series,
    this.focusByField = const {},
    this.safraStart,
    this.currentTotals = const {},
    this.previousTotals = const {},
    this.ndviUnavailable = false,
    this.occurrenceError,
    this.fieldError,
  });

  /// Período realmente usado (safra sem plantio cai em 30 dias).
  final PainelPeriodOption option;
  final EvolutionPeriod period;
  final List<FieldEvolutionSeries> series;
  final Map<String, FieldFocus> focusByField;

  /// Plantio mais antigo dos talhões do cliente. Null = safra indisponível.
  final DateTime? safraStart;

  /// Ocorrências por tipo no período e no período anterior de mesmo tamanho.
  final Map<PestKind, int> currentTotals;
  final Map<PestKind, int> previousTotals;

  /// Histórico NDVI não pôde ser lido (o resto continua).
  final bool ndviUnavailable;
  final Object? occurrenceError;
  final Object? fieldError;

  bool get safraAvailable => safraStart != null;
  bool get hasError => occurrenceError != null || fieldError != null;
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
