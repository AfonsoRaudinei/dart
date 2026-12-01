import 'package:flutter/material.dart';

import 'soy_phenology.dart';

/// Parâmetros de manejo da soja por fazenda. ADR-066.
class SoyManejoParams {
  const SoyManejoParams({
    this.emergenciaDias = 5,
    this.posEmergenteDias = 25,
    this.fungPrimeiroDias = 5,
    this.fungIntervaloDias = 15,
    this.colheitaAntecipacaoDias = 5,
  });

  final int emergenciaDias;
  final int posEmergenteDias;
  final int fungPrimeiroDias;
  final int fungIntervaloDias;
  final int colheitaAntecipacaoDias;

  static const defaults = SoyManejoParams();

  SoyManejoParams copyWith({
    int? emergenciaDias,
    int? posEmergenteDias,
    int? fungPrimeiroDias,
    int? fungIntervaloDias,
    int? colheitaAntecipacaoDias,
  }) {
    return SoyManejoParams(
      emergenciaDias: emergenciaDias ?? this.emergenciaDias,
      posEmergenteDias: posEmergenteDias ?? this.posEmergenteDias,
      fungPrimeiroDias: fungPrimeiroDias ?? this.fungPrimeiroDias,
      fungIntervaloDias: fungIntervaloDias ?? this.fungIntervaloDias,
      colheitaAntecipacaoDias:
          colheitaAntecipacaoDias ?? this.colheitaAntecipacaoDias,
    );
  }
}

enum SoyManejoStageKind {
  emergencia,
  posEmergente,
  fungicida1,
  fungicida2,
  fungicida3,
  fungicida4,
  dessecacao,
  colheita,
}

class SoyManejoStage {
  const SoyManejoStage({
    required this.kind,
    required this.label,
    required this.date,
    required this.dap,
    required this.dae,
  });

  final SoyManejoStageKind kind;
  final String label;
  final DateTime date;
  final int dap;
  final int dae;
}

class SoyManejoCronograma {
  const SoyManejoCronograma({
    required this.plantio,
    required this.emergencia,
    required this.stages,
    required this.cicloDias,
  });

  final DateTime plantio;
  final DateTime emergencia;
  final List<SoyManejoStage> stages;
  final int cicloDias;
}

DateTime _calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

DateTime _addCalendarDays(DateTime from, int days) {
  final base = _calendarDay(from);
  return DateTime(base.year, base.month, base.day + days);
}

int _dap(DateTime plantio, DateTime stage) {
  return _calendarDay(stage).difference(_calendarDay(plantio)).inDays;
}

int _dae(DateTime emergencia, DateTime stage) {
  return _calendarDay(stage).difference(_calendarDay(emergencia)).inDays;
}

/// Cultura vazia ou soja conta como soja (ADR-062).
bool culturaUsaManejoSoja(String? cultura) {
  final value = cultura?.trim().toLowerCase() ?? '';
  if (value.isEmpty) return true;
  return value == 'soja';
}

/// Cronograma de manejo calculado. Null sem data de plantio.
SoyManejoCronograma? calcularCronogramaSoja({
  required String? dataPlantioIso,
  required int? cicloDias,
  SoyManejoParams params = SoyManejoParams.defaults,
}) {
  final plantio = parseSoyIsoDate(dataPlantioIso);
  if (plantio == null) return null;
  final ciclo = cicloDias;
  if (ciclo == null || ciclo <= 0) return null;

  final emergencia = _addCalendarDays(plantio, params.emergenciaDias);
  final posEmergente = _addCalendarDays(emergencia, params.posEmergenteDias);
  final fung1 = _addCalendarDays(posEmergente, params.fungPrimeiroDias);
  final fung2 = _addCalendarDays(fung1, params.fungIntervaloDias);
  final fung3 = _addCalendarDays(fung2, params.fungIntervaloDias);
  final fung4 = _addCalendarDays(fung3, params.fungIntervaloDias);
  final colheita = _addCalendarDays(
    plantio,
    ciclo - params.colheitaAntecipacaoDias,
  );

  SoyManejoStage stage(
    SoyManejoStageKind kind,
    String label,
    DateTime date,
  ) {
    return SoyManejoStage(
      kind: kind,
      label: label,
      date: date,
      dap: _dap(plantio, date),
      dae: _dae(emergencia, date),
    );
  }

  final stages = <SoyManejoStage>[
    stage(SoyManejoStageKind.emergencia, 'Emergência', emergencia),
    stage(SoyManejoStageKind.posEmergente, 'Pós-emergente', posEmergente),
    stage(SoyManejoStageKind.fungicida1, 'Fungicida 1', fung1),
    stage(SoyManejoStageKind.fungicida2, 'Fungicida 2', fung2),
    stage(SoyManejoStageKind.fungicida3, 'Fungicida 3', fung3),
    stage(SoyManejoStageKind.fungicida4, 'Fungicida 4', fung4),
    stage(SoyManejoStageKind.dessecacao, 'Dessecação', colheita),
    stage(SoyManejoStageKind.colheita, 'Colheita', colheita),
  ];

  return SoyManejoCronograma(
    plantio: _calendarDay(plantio),
    emergencia: emergencia,
    stages: stages,
    cicloDias: ciclo,
  );
}

/// Tokens de proximidade de uma ação ainda programada. ADR-066.
/// A cor de ação feita ou sem resposta está em `soyManejoStatusColor`.
Color soyManejoProximityColor(DateTime stage, DateTime today) {
  final diff =
      _calendarDay(stage).difference(_calendarDay(today)).inDays;
  if (diff <= 7) return const Color(0xFFFFE0B2);
  if (diff <= 14) return const Color(0xFFDCEEFB);
  if (diff <= 30) return const Color(0xFFBDD7EE);
  return const Color(0xFF9DC3E6);
}

/// Próximas etapas a partir de [today], em ordem cronológica.
List<SoyManejoStage> proximasEtapasManejoSoja(
  SoyManejoCronograma cronograma, {
  DateTime? today,
  int limit = 5,
}) {
  final ref = _calendarDay(today ?? DateTime.now());
  final upcoming = cronograma.stages
      .where((stage) => !stage.date.isBefore(ref))
      .toList(growable: false);
  if (upcoming.length <= limit) return upcoming;
  return upcoming.sublist(0, limit);
}