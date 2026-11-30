import 'package:flutter/material.dart';

import '../../../../core/domain/soy_manejo_confirmation.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'producer_plantios_providers.dart';
import 'producer_plantios_section_card.dart';

class ProducerPlantiosLegend extends StatelessWidget {
  const ProducerPlantiosLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    Color ahead(int days) =>
        soyManejoProximityColor(today.add(Duration(days: days)), today);
    final status = [
      ('Feita', kSoyManejoDoneColor),
      ('Aguardando confirmação', kSoyManejoWaitingColor),
      ('Não feita', kSoyManejoNotDoneColor),
    ];
    final programmed = [
      ('Em até 7 dias', ahead(1)),
      ('8–14 dias', ahead(10)),
      ('15–30 dias', ahead(20)),
      ('30+ dias', ahead(45)),
    ];

    return ProducerPlantiosSectionCard(
      section: PlantiosSection.legenda,
      icon: Icons.palette_outlined,
      title: 'Legenda das cores',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Situação',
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
              for (final sample in status)
                _LegendChip(label: sample.$1, color: sample.$2),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Programadas · quando acontecem',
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
              for (final sample in programmed)
                _LegendChip(label: sample.$1, color: sample.$2),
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
      ),
    );
  }
}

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
