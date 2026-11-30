import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

Future<void> showProducerPlantiosScheduleSheet({
  required BuildContext context,
  required ProducerCropPlanting planting,
  required SoyManejoParams params,
  required SoyManejoCronograma? cronograma,
}) {
  return showSoloForteSheet<void>(
    context: context,
    maxHeightFraction: 0.9,
    builder: (ctx) => _ScheduleBody(
      planting: planting,
      params: params,
      cronograma: cronograma,
    ),
  );
}

class _ScheduleBody extends StatelessWidget {
  const _ScheduleBody({
    required this.planting,
    required this.params,
    required this.cronograma,
  });

  final ProducerCropPlanting planting;
  final SoyManejoParams params;
  final SoyManejoCronograma? cronograma;

  @override
  Widget build(BuildContext context) {
    final format = DateFormat('dd/MM/yyyy');
    final today = DateTime.now();
    final stages = cronograma?.stages ?? const <SoyManejoStage>[];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            planting.fieldName,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: context.premiumTextPrimary,
            ),
          ),
          if (planting.farmName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                planting.farmName,
                planting.material ?? '',
                planting.cultura ?? '',
              ].where((v) => v.trim().isNotEmpty).join(' · '),
              style: TextStyle(
                fontSize: 13,
                color: context.premiumTextSecondary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (stages.isEmpty)
            Text(
              'Informe plantio e ciclo para ver o cronograma.',
              style: TextStyle(color: context.premiumTextSecondary),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.55,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: stages.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final stage = stages[index];
                  final color = soyManejoProximityColor(stage.date, today);
                  return Container(
                    key: Key('producer-schedule-${stage.kind.name}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(
                        PremiumTokens.borderRadiusSm,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            stage.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: context.premiumTextPrimary,
                            ),
                          ),
                        ),
                        Text(
                          format.format(stage.date),
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: context.premiumTextPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'DAP ${stage.dap}',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.premiumTextSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'DAE ${stage.dae}',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.premiumTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}