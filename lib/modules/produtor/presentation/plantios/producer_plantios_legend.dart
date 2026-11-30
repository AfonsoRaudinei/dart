import 'package:flutter/material.dart';

import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

class ProducerPlantiosLegend extends StatelessWidget {
  const ProducerPlantiosLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final samples = [
      ('Concluída', _calendarDay(today).subtract(const Duration(days: 3))),
      ('Até 7 dias', today),
      ('8–14 dias', today.add(const Duration(days: 10))),
      ('15–30 dias', today.add(const Duration(days: 20))),
      ('30+ dias', today.add(const Duration(days: 45))),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Legenda · proximidade',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.premiumTextSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final sample in samples)
              _LegendChip(
                label: sample.$1,
                color: soyManejoProximityColor(sample.$2, today),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'DAP = dias após o plantio · DAE = dias após a emergência (calculada)',
          style: TextStyle(
            fontSize: 12,
            color: context.premiumTextTertiary,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

DateTime _calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: context.premiumTextPrimary),
      ),
    );
  }
}