import 'package:flutter/material.dart';

import '../../../../core/domain/field_evolution_series.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'painel_chart_palette.dart';

/// Linha por talhão, coluna por semana; cor = pior nível da semana.
class PressureHeatmap extends StatelessWidget {
  const PressureHeatmap({super.key, required this.rows});

  /// (nome do talhão, semanas) na mesma grade de semanas.
  final List<(String, List<EvolutionWeek>)> rows;

  static const _limit = 12;

  @override
  Widget build(BuildContext context) {
    final visible = rows.take(_limit).toList();
    final hidden = rows.length - visible.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (name, weeks) in visible)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                ),
                for (final week in weeks)
                  Expanded(
                    child: Container(
                      height: 18,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: _cellColor(context, week),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'E mais $hidden talhões.',
              style: TextStyle(
                fontSize: 12,
                color: context.premiumTextSecondary,
              ),
            ),
          ),
        const SizedBox(height: 8),
        PainelLegend(
          items: [
            (context.premiumHairline, 'Sem registro'),
            (painelLevelColor(context, null), 'Sem nível'),
            for (final level in [1, 2, 3])
              (painelLevelColor(context, level), painelLevelLabel(level)),
          ],
        ),
      ],
    );
  }

  static Color _cellColor(BuildContext context, EvolutionWeek week) {
    if (week.total == 0) return context.premiumHairline;
    return painelLevelColor(context, week.worstLevel);
  }
}
