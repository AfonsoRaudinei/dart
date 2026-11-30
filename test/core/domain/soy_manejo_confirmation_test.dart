import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/domain/soy_manejo_confirmation.dart';
import 'package:soloforte_app/core/domain/soy_manejo_schedule.dart';

SoyManejoConfirmation _answer({
  required bool done,
  required DateTime at,
  String id = 'a',
  String cycle = 'safra:2026/2027',
}) {
  return SoyManejoConfirmation(
    id: id,
    fieldId: 'talhao-1',
    cycleKey: cycle,
    stage: SoyManejoStageKind.fungicida1.name,
    done: done,
    doneDate: done ? '2026-12-02' : null,
    reason: null,
    answeredBy: 'u1',
    answeredByName: '',
    answeredByRole: '',
    answeredAt: at,
  );
}

void main() {
  final today = DateTime(2026, 12, 10, 15);

  test('data passada ou de hoje sem resposta não conclui: aguarda', () {
    for (final date in [DateTime(2026, 11, 1), DateTime(2026, 12, 10)]) {
      expect(
        soyManejoStatus(latest: null, stageDate: date, today: today),
        SoyManejoStatus.aguardando,
      );
    }
    expect(
      soyManejoStatus(
        latest: null,
        stageDate: DateTime(2026, 12, 11),
        today: today,
      ),
      SoyManejoStatus.programada,
    );
  });

  test('resposta define feita ou não feita, mesmo antes da data', () {
    for (final done in [true, false]) {
      expect(
        soyManejoStatus(
          latest: _answer(done: done, at: today),
          stageDate: DateTime(2027, 1, 1),
          today: today,
        ),
        done ? SoyManejoStatus.feita : SoyManejoStatus.naoFeita,
      );
    }
  });

  test('cópia do vínculo e suas partes usam o id do talhão original', () {
    expect(soyManejoFieldId('talhao-1'), 'talhao-1');
    expect(soyManejoFieldId('vinc_talhao-1'), 'talhao-1');
    expect(soyManejoFieldId('vinc_talhao-1__parte_2'), 'talhao-1');
  });

  test('vale a resposta mais recente e as anteriores ficam no histórico', () {
    final book = SoyManejoConfirmationBook([
      _answer(id: 'velha', done: false, at: DateTime.utc(2026, 12, 3)),
      _answer(id: 'nova', done: true, at: DateTime.utc(2026, 12, 4)),
    ]);

    final history = book.history(
      drawingId: 'vinc_talhao-1',
      cycleKey: 'safra:2026/2027',
      stage: SoyManejoStageKind.fungicida1,
    );

    expect(history.map((item) => item.id), ['nova', 'velha']);
  });

  test('resposta de uma safra não aparece na seguinte', () {
    final book = SoyManejoConfirmationBook([_answer(done: true, at: today)]);

    expect(
      book.latest(
        drawingId: 'talhao-1',
        cycleKey: soyManejoCycleKey(
          safra: '2027/2028',
          dataPlantioIso: '2027-10-28',
        ),
        stage: SoyManejoStageKind.fungicida1,
      ),
      isNull,
    );
    expect(
      soyManejoCycleKey(safra: ' ', dataPlantioIso: '2026-10-28'),
      'plantio:2026-10-28',
    );
  });
}
