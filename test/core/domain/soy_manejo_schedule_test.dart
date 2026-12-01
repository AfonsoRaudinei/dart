import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:soloforte_app/core/domain/soy_manejo_schedule.dart';

void main() {
  final format = DateFormat('dd/MM/yyyy');

  test('defaults Talhão 1 planilha plantio 28/10/2026 ciclo 110', () {
    final cronograma = calcularCronogramaSoja(
      dataPlantioIso: '2026-10-28',
      cicloDias: 110,
    );
    expect(cronograma, isNotNull);

    final dates = cronograma!.stages
        .where(
          (stage) => stage.kind != SoyManejoStageKind.dessecacao,
        )
        .map((stage) => format.format(stage.date))
        .toList();

    expect(dates, [
      '02/11/2026',
      '27/11/2026',
      '02/12/2026',
      '17/12/2026',
      '01/01/2027',
      '16/01/2027',
      '10/02/2027',
    ]);
  });

  test('sem plantio retorna null', () {
    expect(
      calcularCronogramaSoja(dataPlantioIso: null, cicloDias: 110),
      isNull,
    );
    expect(
      calcularCronogramaSoja(dataPlantioIso: '', cicloDias: 110),
      isNull,
    );
  });

  test('DAP e DAE da emergência', () {
    final cronograma = calcularCronogramaSoja(
      dataPlantioIso: '2026-10-28',
      cicloDias: 110,
    );
    final emergencia = cronograma!.stages.first;
    expect(emergencia.dap, 5);
    expect(emergencia.dae, 0);
  });
}