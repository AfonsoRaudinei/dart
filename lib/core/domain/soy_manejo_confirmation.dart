import 'package:flutter/material.dart';

import 'soy_manejo_schedule.dart';

/// Confirmação das ações do manejo da soja. ADR-068.
enum SoyManejoStatus { programada, aguardando, feita, naoFeita }

/// Uma resposta. Corrigir cria outra; as anteriores ficam no histórico.
class SoyManejoConfirmation {
  const SoyManejoConfirmation({
    required this.id,
    required this.fieldId,
    required this.cycleKey,
    required this.stage,
    required this.done,
    required this.doneDate,
    required this.reason,
    required this.answeredBy,
    required this.answeredByName,
    required this.answeredByRole,
    required this.answeredAt,
  });

  final String id;

  /// Id do talhão original, sem prefixo de cópia. Ver [soyManejoFieldId].
  final String fieldId;
  final String cycleKey;

  /// `SoyManejoStageKind.name`.
  final String stage;
  final bool done;

  /// `yyyy-MM-dd`. Só quando [done].
  final String? doneDate;

  /// Só quando não [done].
  final String? reason;
  final String answeredBy;
  final String answeredByName;
  final String answeredByRole;
  final DateTime answeredAt;
}

/// O talhão do consultor aparece no aparelho do produtor como `vinc_<id>`
/// (ou `vinc_<id>__parte_N`). Os dois precisam gravar no mesmo id.
String soyManejoFieldId(String drawingId) {
  var id = drawingId.trim();
  if (id.startsWith('vinc_')) id = id.substring('vinc_'.length);
  final part = id.indexOf('__parte_');
  return part < 0 ? id : id.substring(0, part);
}

/// Separa as respostas por safra. Sem safra, usa a data de plantio.
String soyManejoCycleKey({
  required String? safra,
  required String? dataPlantioIso,
}) {
  final season = safra?.trim().toLowerCase() ?? '';
  if (season.isNotEmpty) return 'safra:$season';
  return 'plantio:${dataPlantioIso?.trim() ?? ''}';
}

/// Respostas carregadas, da mais recente para a mais antiga.
class SoyManejoConfirmationBook {
  SoyManejoConfirmationBook(Iterable<SoyManejoConfirmation> records) {
    final sorted = records.toList()
      ..sort((a, b) => b.answeredAt.compareTo(a.answeredAt));
    for (final record in sorted) {
      _byAction
          .putIfAbsent(
            _key(record.fieldId, record.cycleKey, record.stage),
            () => [],
          )
          .add(record);
    }
  }

  SoyManejoConfirmationBook.empty() : this(const []);

  final Map<String, List<SoyManejoConfirmation>> _byAction = {};

  static String _key(String fieldId, String cycleKey, String stage) =>
      '$fieldId|$cycleKey|$stage';

  List<SoyManejoConfirmation> history({
    required String drawingId,
    required String cycleKey,
    required SoyManejoStageKind stage,
  }) {
    return _byAction[_key(
          soyManejoFieldId(drawingId),
          cycleKey,
          stage.name,
        )] ??
        const [];
  }

  SoyManejoConfirmation? latest({
    required String drawingId,
    required String cycleKey,
    required SoyManejoStageKind stage,
  }) {
    final records = history(
      drawingId: drawingId,
      cycleKey: cycleKey,
      stage: stage,
    );
    return records.isEmpty ? null : records.first;
  }
}

/// Passar da data não conclui nada: sem resposta, fica aguardando.
SoyManejoStatus soyManejoStatus({
  required SoyManejoConfirmation? latest,
  required DateTime stageDate,
  required DateTime today,
}) {
  if (latest != null) {
    return latest.done ? SoyManejoStatus.feita : SoyManejoStatus.naoFeita;
  }
  final stage = DateTime(stageDate.year, stageDate.month, stageDate.day);
  final reference = DateTime(today.year, today.month, today.day);
  return stage.isAfter(reference)
      ? SoyManejoStatus.programada
      : SoyManejoStatus.aguardando;
}

const kSoyManejoDoneColor = Color(0xFFE2F0D9);
const kSoyManejoWaitingColor = Color(0xFFFFCDD2);
const kSoyManejoNotDoneColor = Color(0xFFD9D9D9);

/// Cor da ação. As faixas de dias valem só para a ação programada.
Color soyManejoStatusColor(
  SoyManejoStatus status, {
  required DateTime stageDate,
  required DateTime today,
}) {
  return switch (status) {
    SoyManejoStatus.feita => kSoyManejoDoneColor,
    SoyManejoStatus.aguardando => kSoyManejoWaitingColor,
    SoyManejoStatus.naoFeita => kSoyManejoNotDoneColor,
    SoyManejoStatus.programada => soyManejoProximityColor(stageDate, today),
  };
}
