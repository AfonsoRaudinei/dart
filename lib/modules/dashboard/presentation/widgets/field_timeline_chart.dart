import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/domain/field_evolution_series.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'painel_chart_palette.dart';

/// NDVI em linha; cada dia com ocorrência é uma linha vertical na cor do pior
/// nível do dia, com o estádio gravado no topo.
class FieldTimelineChart extends StatelessWidget {
  const FieldTimelineChart({super.key, required this.series});

  final FieldEvolutionSeries series;

  @override
  Widget build(BuildContext context) {
    final period = series.period;
    final maxX = (period.lengthDays - 1).toDouble();
    final ndvi = [
      for (final point in series.points)
        if (point.ndviMean != null) FlSpot(_x(point.day), point.ndviMean!),
    ];
    final minNdvi = ndvi.fold<double>(0, (m, s) => s.y < m ? s.y : m);
    final accent = Theme.of(context).colorScheme.primary;
    final labelEvery = (period.lengthDays / 4).ceil().clamp(1, 1000);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 160,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: maxX < 1 ? 1 : maxX,
              minY: minNdvi < 0 ? minNdvi : 0,
              maxY: 1,
              lineTouchData: const LineTouchData(enabled: false),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: 0.25,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: context.premiumHairline, strokeWidth: 0.5),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  axisNameWidget: Text('NDVI', style: painelAxisStyle(context)),
                  sideTitles: SideTitles(
                    showTitles: ndvi.isNotEmpty,
                    reservedSize: 30,
                    interval: 0.5,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        value.toStringAsFixed(1).replaceAll('.', ','),
                        style: painelAxisStyle(context),
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 22,
                    interval: labelEvery.toDouble(),
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        painelShortDay(
                          DateTime(
                            period.start.year,
                            period.start.month,
                            period.start.day + value.toInt(),
                          ),
                        ),
                        style: painelAxisStyle(context),
                      ),
                    ),
                  ),
                ),
              ),
              extraLinesData: ExtraLinesData(
                verticalLines: [
                  for (final point in series.points)
                    if (point.hasOccurrence)
                      VerticalLine(
                        x: _x(point.day),
                        color: painelLevelColor(context, _worst(point)),
                        strokeWidth: 2,
                        dashArray: const [4, 3],
                        label: VerticalLineLabel(
                          show: point.stageLabel != null,
                          alignment: Alignment.topRight,
                          padding: const EdgeInsets.only(left: 2, bottom: 2),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: context.premiumTextSecondary,
                          ),
                          labelResolver: (_) => _shortStage(point.stageLabel),
                        ),
                      ),
                ],
              ),
              lineBarsData: [
                if (ndvi.isNotEmpty)
                  LineChartBarData(
                    spots: ndvi,
                    color: accent,
                    barWidth: 2,
                    isCurved: false,
                    dotData: const FlDotData(show: true),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (ndvi.isEmpty)
          Text(
            'Sem imagem NDVI no aparelho neste período.',
            style: TextStyle(fontSize: 12, color: context.premiumTextSecondary),
          )
        else
          PainelLegend(
            items: [
              (accent, 'NDVI'),
              for (final level in [1, 2, 3])
                (painelLevelColor(context, level), painelLevelLabel(level)),
            ],
          ),
      ],
    );
  }

  double _x(DateTime day) => DateTime.utc(day.year, day.month, day.day)
      .difference(
        DateTime.utc(
          series.period.start.year,
          series.period.start.month,
          series.period.start.day,
        ),
      )
      .inDays
      .toDouble();

  static int? _worst(EvolutionPoint point) {
    if (point.pressure.isEmpty) return null;
    return point.pressure.values.reduce((a, b) => a > b ? a : b);
  }

  /// `V3 - 3ª Trifoliolada` → `V3`.
  static String _shortStage(String? stage) {
    final value = stage?.trim() ?? '';
    if (value.isEmpty) return '';
    final cut = value.split(RegExp(r'\s+-\s+|\s')).first;
    return cut.length > 6 ? cut.substring(0, 6) : cut;
  }
}
