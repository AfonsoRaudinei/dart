import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/domain/soy_manejo_confirmation.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'producer_plantios_providers.dart';
import 'producer_plantios_section_card.dart';

const _limit = 6;

const _months = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];

/// Uma ação do cronograma, com a situação dela.
class ProducerPlannedAction {
  const ProducerPlannedAction({
    required this.fieldName,
    required this.farmName,
    required this.stage,
    required this.status,
    required this.onTap,
  });

  final String fieldName;
  final String farmName;
  final SoyManejoStage stage;
  final SoyManejoStatus status;
  final VoidCallback onTap;

  /// Ação e fazenda, abaixo do nome do talhão.
  String get detail =>
      farmName.isEmpty ? stage.label : '${stage.label} · $farmName';
}

/// O que espera resposta vem antes do que ainda vai acontecer.
class ProducerPlantiosActivities extends StatelessWidget {
  const ProducerPlantiosActivities({super.key, required this.actions});

  final List<ProducerPlannedAction> actions;

  @override
  Widget build(BuildContext context) {
    final waiting = _sorted(SoyManejoStatus.aguardando);
    final upcoming = _sorted(SoyManejoStatus.programada);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (waiting.isNotEmpty) ...[
          ProducerPlantiosSectionCard(
            section: PlantiosSection.aguardando,
            icon: Icons.pending_actions_outlined,
            title: 'Aguardando sua confirmação',
            count: waiting.length,
            countColor: kSoyManejoWaitingColor,
            child: _ActionList(items: waiting),
          ),
          const SizedBox(height: 12),
        ],
        if (upcoming.isNotEmpty) ...[
          ProducerPlantiosSectionCard(
            section: PlantiosSection.proximas,
            icon: Icons.event_outlined,
            title: 'Próximas atividades',
            count: upcoming.length,
            child: _ActionList(items: upcoming),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  List<ProducerPlannedAction> _sorted(SoyManejoStatus status) {
    return actions.where((action) => action.status == status).toList()
      ..sort((a, b) => a.stage.date.compareTo(b.stage.date));
  }
}

class _ActionList extends StatelessWidget {
  const _ActionList({required this.items});

  final List<ProducerPlannedAction> items;

  @override
  Widget build(BuildContext context) {
    final hidden = items.length - _limit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items.take(_limit)) ...[
          Container(
            height: PremiumTokens.hairlineThickness,
            color: context.premiumHairline,
          ),
          _ActionRow(item: item),
        ],
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Mais $hidden nos cartões dos talhões.',
              style: TextStyle(
                fontSize: 12,
                color: context.premiumTextTertiary,
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.item});

  final ProducerPlannedAction item;

  @override
  Widget build(BuildContext context) {
    final date = item.stage.date;
    return InkWell(
      onTap: item.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Semantics(
              label: DateFormat('dd/MM/yyyy').format(date),
              excludeSemantics: true,
              child: Container(
                width: 44,
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: soyManejoStatusColor(
                    item.status,
                    stageDate: date,
                    today: DateTime.now(),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text(
                      date.day.toString().padLeft(2, '0'),
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    Text(
                      _months[date.month - 1],
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.2,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.fieldName,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.detail,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.premiumTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: context.premiumTextTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
