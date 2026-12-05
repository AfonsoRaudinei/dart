import 'package:flutter/material.dart';

import '../../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../../core/domain/soy_manejo_confirmation.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/ui/soy_manejo/soy_manejo_sheet.dart';

/// Texto do talhão que ainda não tem datas de manejo. Sem nada que o produtor
/// possa preencher, o próximo passo é falar com o consultor.
String producerPlantingPendingMessage(ProducerCropPlanting planting) {
  final missing =
      (planting.dataPlantio?.trim() ?? '').isEmpty ||
      planting.cicloDias == null;
  if (!missing) return 'Ainda não há datas de manejo para este talhão.';
  return planting.plantioEditable || planting.cicloEditable
      ? 'Preencha o plantio e o ciclo para ver as datas deste talhão.'
      : 'Este talhão ainda está sem plantio ou ciclo. Fale com seu consultor.';
}

/// Confirmar uma ação vale também para talhão do consultor: não altera o
/// plantio nem o desenho.
Future<void> showProducerPlantiosScheduleSheet({
  required BuildContext context,
  required ProducerCropPlanting planting,
  required SoyManejoCronograma? cronograma,
}) {
  return showSoyManejoSheet(
    context: context,
    drawingId: planting.fieldId,
    title: planting.fieldName,
    subtitle: [
      planting.farmName,
      planting.material ?? '',
      planting.cultura ?? '',
    ].where((value) => value.trim().isNotEmpty).join(' · '),
    cycleKey: soyManejoCycleKey(
      safra: planting.safra,
      dataPlantioIso: planting.dataPlantio,
    ),
    cronograma: cronograma,
    pendingMessage: producerPlantingPendingMessage(planting),
  );
}
