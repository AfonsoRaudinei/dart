import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/domain/field_evolution_series.dart';
import '../../../../core/domain/soy_phenology.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'painel_chart_palette.dart';

/// Estádio observado × estádio esperado pelos dias após a emergência (soja).
class StageRhythmChart extends StatelessWidget {
  const StageRhythmChart({super.key, required this.series});

  final FieldEvolutionSeries series;

  /// Próximo passo quando o gráfico não pode ser desenhado; null = desenha.
  static String? missingReason(FieldEvolutionSeries series) {
    if (!series.isSoy) return 'Ritmo da safra só para soja.';
    if (series.emergencia == null) {
      return 'Informe a emergência no talhão para ver o ritmo da safra.';
    }
    final observed = series.points.any(
      (p) => p.stageOrder != null && p.dae != null,
    );
    if (!observed) {
      return 'Registre o estádio nas ocorrências para ver o ritmo da safra.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final reason = missingReason(series);
    if (reason != null) {
      return Text(
        reason,
        style: TextStyle(fontSize: 12, color: context.premiumTextSecondary),
      );
    }
    final observed = [
      for (final p in series.points)
        if (p.stageOrder != null && p.dae != null)
          FlSpot(p.dae!.toDouble(), p.stageOrder!.toDouble()),
    ];
    final expected = [
      for (final p in series.points)
        if (p.expectedStageOrder != null && p.dae != null)
          FlSpot(p.dae!.toDouble(), p.expectedStageOrder!.toDouble()),
    ];
    final all = [...observed, ...expected];
    final minX = all.map((s) => s.x).reduce((a, b) => a < b ? a : b);
    var maxX = all.map((s) => s.x).reduce((a, b) => a > b ? a : b);
    if (maxX <= minX) maxX = minX + 1;
    final maxY = all.map((s) => s.y).reduce((a, b) => a > b ? a : b) + 1;
    final observedColor = Theme.of(context).colorScheme.primary;
    final expectedColor = context.premiumTextTertiary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 150,
          child: LineChart(
            LineChartData(
              minX: minX,
              maxX: maxX,
              minY: 0,
              maxY: maxY.clamp(1, (kEstadios.length - 1).toDouble()),
              lineTouchData: const LineTouchData(enabled: false),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: 2,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: context.premiumHairline, strokeWidth: 0.5),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 34,
                    interval: 2,
                    getTitlesWidget: (value, meta) {
                      final i = value.round();
                      if (i < 0 || i >= kEstadios.length) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          kEstadios[i].code,
                          style: painelAxisStyle(context),
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  axisNameWidget: Text(
                    'Dias após a emergência',
                    style: painelAxisStyle(context),
                  ),
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 20,
                    interval: ((maxX - minX) / 4).ceilToDouble().clamp(1, 365),
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        value.toInt().toString(),
                        style: painelAxisStyle(context),
                      ),
                    ),
                  ),
                ),
              ),
              lineBarsData: [
                if (expected.isNotEmpty)
                  LineChartBarData(
                    spots: expected,
                    isStepLineChart: true,
                    color: expectedColor,
                    barWidth: 1.5,
                    dashArray: const [5, 4],
                    dotData: const FlDotData(show: false),
                  ),
                LineChartBarData(
                  spots: observed,
                  color: observedColor,
                  barWidth: 2,
                  dotData: const FlDotData(show: true),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        PainelLegend(
          items: [
            (observedColor, 'Observado'),
            (expectedColor, 'Esperado pelo DAE'),
          ],
        ),
      ],
    );
  }
}
