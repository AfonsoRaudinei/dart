import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

class ProducerPlantiosMonthCalendar extends StatelessWidget {
  const ProducerPlantiosMonthCalendar({
    super.key,
    required this.month,
    required this.stagesByDay,
    this.onPreviousMonth,
    this.onNextMonth,
  });

  final DateTime month;
  final Map<DateTime, List<SoyManejoStage>> stagesByDay;
  final VoidCallback? onPreviousMonth;
  final VoidCallback? onNextMonth;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final startWeekday = first.weekday;
    final today = DateTime.now();
    final label = DateFormat('MMMM yyyy', 'pt_BR').format(first);

    final cells = <Widget>[
      ...List.generate(
        startWeekday - 1,
        (_) => const SizedBox.shrink(),
      ),
      for (var day = 1; day <= daysInMonth; day++)
        _DayCell(
          date: DateTime(month.year, month.month, day),
          stages: stagesByDay[DateTime(month.year, month.month, day)] ??
              const [],
          today: today,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onPreviousMonth,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.premiumTextPrimary,
                ),
              ),
            ),
            IconButton(
              onPressed: onNextMonth,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: cells,
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.stages,
    required this.today,
  });

  final DateTime date;
  final List<SoyManejoStage> stages;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final color = stages.isEmpty
        ? Colors.transparent
        : soyManejoProximityColor(stages.first.date, today);

    return Container(
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: stages.isEmpty ? null : color.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: context.premiumHairline,
          width: PremiumTokens.hairlineThickness,
        ),
      ),
      child: Center(
        child: Text(
          '${date.day}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: stages.isNotEmpty ? FontWeight.w700 : FontWeight.w400,
            color: context.premiumTextPrimary,
          ),
        ),
      ),
    );
  }
}

Map<DateTime, List<SoyManejoStage>> groupStagesByCalendarDay(
  Iterable<SoyManejoStage> stages,
) {
  final map = <DateTime, List<SoyManejoStage>>{};
  for (final stage in stages) {
    final key = DateTime(stage.date.year, stage.date.month, stage.date.day);
    map.putIfAbsent(key, () => []).add(stage);
  }
  return map;
}