// Marcadores de registros de outros módulos no calendário da agenda (ADR-073).
// PROIBIDO: importar lib/modules/ neste arquivo.
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum CalendarMarkKind { occurrence, marketingCase }

class CalendarMark {
  const CalendarMark({
    required this.id,
    required this.kind,
    required this.date,
    required this.title,
    this.subtitle,
    this.clientId,
    this.lat,
    this.lng,
  });

  final String id;
  final CalendarMarkKind kind;

  /// Data de registro, no horário local.
  final DateTime date;
  final String title;
  final String? subtitle;
  final String? clientId;
  final double? lat;
  final double? lng;
}

/// Ocorrências como marcadores. Implementação registrada no `main.dart`;
/// sem override, o calendário fica só com os eventos.
final calendarOccurrenceMarksProvider =
    FutureProvider.autoDispose<List<CalendarMark>>((ref) async => const []);
