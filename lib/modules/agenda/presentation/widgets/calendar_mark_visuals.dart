import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/contracts/calendar_marks.dart';
import '../../../../core/router/app_routes.dart';

IconData calendarMarkIcon(CalendarMarkKind kind) => switch (kind) {
  CalendarMarkKind.occurrence => Icons.warning_rounded,
  CalendarMarkKind.marketingCase => Icons.star_rounded,
};

Color calendarMarkColor(CalendarMarkKind kind) => switch (kind) {
  CalendarMarkKind.occurrence => Colors.orange.shade700,
  CalendarMarkKind.marketingCase => Colors.green.shade700,
};

/// Rota do mapa no ponto do registro; null quando não há coordenada.
String? calendarMarkMapRoute(CalendarMark mark) {
  final lat = mark.lat;
  final lng = mark.lng;
  if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;
  return '${AppRoutes.map}?modo=foco&lat=$lat&lng=$lng';
}

class CalendarMarksLegend extends StatelessWidget {
  const CalendarMarksLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    Widget item(CalendarMarkKind kind, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(calendarMarkIcon(kind), size: 14, color: calendarMarkColor(kind)),
        const SizedBox(width: 4),
        Text(label, style: style),
      ],
    );
    return Wrap(
      spacing: 16,
      children: [
        item(CalendarMarkKind.occurrence, 'Ocorrência'),
        item(CalendarMarkKind.marketingCase, 'Case'),
      ],
    );
  }
}

class CalendarMarkTile extends StatelessWidget {
  const CalendarMarkTile({super.key, required this.mark});

  final CalendarMark mark;

  @override
  Widget build(BuildContext context) {
    final route = calendarMarkMapRoute(mark);
    return ListTile(
      leading: Icon(
        calendarMarkIcon(mark.kind),
        color: calendarMarkColor(mark.kind),
      ),
      title: Text(mark.title),
      subtitle: mark.subtitle == null
          ? null
          : Text(mark.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: route == null ? null : const Icon(Icons.map_outlined),
      onTap: route == null ? null : () => context.go(route),
    );
  }
}
