import 'package:flutter/material.dart';

import '../../domain/soy_manejo_confirmation.dart';
import '../../domain/soy_manejo_schedule.dart';
import 'soy_manejo_sheet.dart';

/// Talhão de soja com plantio informado tem cronograma para confirmar.
bool talhaoHasSoyManejo({
  required String? cultura,
  required String? dataPlantioIso,
}) {
  return culturaUsaManejoSoja(cultura) &&
      (dataPlantioIso?.trim() ?? '').isNotEmpty;
}

/// Botão do cartão do talhão no perfil consultor. ADR-068.
class SoyManejoCardButton extends StatelessWidget {
  const SoyManejoCardButton({
    super.key,
    required this.drawingId,
    required this.fieldName,
    required this.cultura,
    required this.safra,
    required this.dataPlantioIso,
    required this.cicloDias,
  });

  final String drawingId;
  final String fieldName;
  final String? cultura;
  final String? safra;
  final String? dataPlantioIso;
  final int? cicloDias;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Manejo da soja',
      icon: const Icon(Icons.event_available_outlined, size: 20),
      onPressed: () => showSoyManejoSheet(
        context: context,
        drawingId: drawingId,
        title: fieldName,
        // Os parâmetros por fazenda são de quem os salvou; aqui vale o padrão.
        subtitle: 'Datas calculadas com o padrão do manejo.',
        cycleKey: soyManejoCycleKey(
          safra: safra,
          dataPlantioIso: dataPlantioIso,
        ),
        cronograma: calcularCronogramaSoja(
          dataPlantioIso: dataPlantioIso,
          cicloDias: cicloDias,
        ),
        pendingMessage:
            'Preencha o ciclo nos dados do talhão para ver as datas.',
      ),
    );
  }
}
