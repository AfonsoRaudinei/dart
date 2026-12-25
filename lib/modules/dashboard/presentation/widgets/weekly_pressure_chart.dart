import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/domain/field_evolution_series.dart';
import '../../../../core/domain/occurrence_pressure.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'painel_chart_palette.dart';

/// Barras empilhadas por tipo de praga, uma por semana.
class WeeklyPressureChart extends StatelessWidget {
  const WeeklyPressureChart({super.key, required this.weeks});

  final List<EvolutionWeek> weeks;

  @override
  Widget build(BuildContext context) {
    final maxTotal = weeks.fold<int>(0, (m, w) => w.total > m ? w.total : m);
    final maxY = maxTotal < 1 ? 1.0 : maxTotal.toDouble();
    final labelEvery = weeks.length <= 6 ? 1 : (weeks.length / 6).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 170,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              minY: 0,
              alignment: BarChartAlignment.spaceAround,
              barTouchData: const BarTouchData(enabled: false),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: _interval(maxY),
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: context.premiumHairline, strokeWidth: 0.5),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    interval: _interval(maxY),
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        value.toInt().toString(),
                        style: painelAxisStyle(context),
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 22,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= weeks.length || i % labelEvery != 0) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          painelShortDay(weeks[i].weekStart),
                          style: painelAxisStyle(context),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < weeks.length; i++) _group(i, weeks[i]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        PainelLegend(
          items: [
            for (final kind in kPestKindOrder)
              (painelPestColor(kind), pestKindLabel(kind)),
          ],
        ),
      ],
    );
  }

  BarChartGroupData _group(int x, EvolutionWeek week) {
    final stack = <BarChartRodStackItem>[];
    var from = 0.0;
    for (final kind in kPestKindOrder) {
      final value = (week.counts[kind] ?? 0).toDouble();
      if (value <= 0) continue;
      stack.add(
        BarChartRodStackItem(from, from + value, painelPestColor(kind)),
      );
      from += value;
    }
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: from,
          width: 12,
          color: Colors.transparent,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
          rodStackItems: stack,
        ),
      ],
    );
  }

  static double _interval(double maxY) {
    if (maxY <= 5) return 1;
    return (maxY / 4).ceilToDouble();
  }
}

/// Uma linha por tipo: total no período, seta contra o período anterior.
class PressureTrendRow extends StatelessWidget {
  const PressureTrendRow({
    super.key,
    required this.current,
    required this.previous,
  });

  final Map<PestKind, int> current;
  final Map<PestKind, int> previous;

  @override
  Widget build(BuildContext context) {
    final kinds = [
      for (final kind in kPestKindOrder)
        if ((current[kind] ?? 0) > 0 || (previous[kind] ?? 0) > 0) kind,
    ];
    if (kinds.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final kind in kinds)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: painelPestColor(kind),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    pestKindLabel(kind),
                    style: TextStyle(
                      fontSize: 14,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                ),
                Text(
                  _trendText(current[kind] ?? 0, previous[kind] ?? 0),
                  key: Key('painel_tendencia_${kind.name}'),
                  style: TextStyle(
                    fontSize: 13,
                    color: context.premiumTextSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _trendText(int now, int before) {
    final arrow = now > before
        ? '↑'
        : now < before
        ? '↓'
        : '=';
    return '$now $arrow antes $before';
  }
}
