import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/domain/soy_manejo_confirmation.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

class ProducerPlantiosMonthCalendar extends StatelessWidget {
  const ProducerPlantiosMonthCalendar({
    super.key,
    required this.month,
    required this.dayColors,
    this.onPreviousMonth,
    this.onNextMonth,
  });

  final DateTime month;
  final Map<DateTime, Color> dayColors;
  final VoidCallback? onPreviousMonth;
  final VoidCallback? onNextMonth;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final startWeekday = first.weekday;
    final label = DateFormat('MMMM yyyy', 'pt_BR').format(first);

    final cells = <Widget>[
      ...List.generate(startWeekday - 1, (_) => const SizedBox.shrink()),
      for (var day = 1; day <= daysInMonth; day++)
        _DayCell(
          date: DateTime(month.year, month.month, day),
          color: dayColors[DateTime(month.year, month.month, day)],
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
  const _DayCell({required this.date, required this.color});

  final DateTime date;

  /// Null quando o dia não tem ação.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final marked = color != null;
    return Container(
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: color?.withValues(alpha: 0.6),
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
            fontWeight: marked ? FontWeight.w700 : FontWeight.w400,
            color: context.premiumTextPrimary,
          ),
        ),
      ),
    );
  }
}

/// Dia com mais de uma ação mostra a que mais pede atenção.
Map<DateTime, Color> soyManejoCalendarDayColors(
  Iterable<({DateTime date, SoyManejoStatus status})> actions, {
  required DateTime today,
}) {
  const priority = [
    SoyManejoStatus.aguardando,
    SoyManejoStatus.programada,
    SoyManejoStatus.naoFeita,
    SoyManejoStatus.feita,
  ];
  final chosen = <DateTime, SoyManejoStatus>{};
  for (final action in actions) {
    final day = DateUtils.dateOnly(action.date);
    final current = chosen[day];
    if (current == null ||
        priority.indexOf(action.status) < priority.indexOf(current)) {
      chosen[day] = action.status;
    }
  }
  return {
    for (final entry in chosen.entries)
      entry.key: soyManejoStatusColor(
        entry.value,
        stageDate: entry.key,
        today: today,
      ),
  };
}
