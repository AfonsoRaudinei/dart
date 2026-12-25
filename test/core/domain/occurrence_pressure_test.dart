import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/domain/occurrence_pressure.dart';

void main() {
  test('pestKindOf aceita acento, sinônimo e rejeita desconhecido', () {
    expect(pestKindOf('Doença'), PestKind.doenca);
    expect(pestKindOf('pragas'), PestKind.insetos);
    expect(pestKindOf('ervas_daninhas'), PestKind.daninhas);
    expect(pestKindOf('plantio'), isNull);
  });

  test('pressureLevel usa a severidade gravada antes do slider', () {
    const gravada = OccurrenceSummary(
      id: 'a',
      type: 'doenca',
      description: '',
      severity: 'Médio',
      metricasJson: '{"doenca":{"severidade":3}}',
    );
    const slider = OccurrenceSummary(
      id: 'b',
      type: 'doenca',
      description: '',
      metricasJson: '{"doenca":{"incidencia":1,"severidade":3}}',
    );
    const vazio = OccurrenceSummary(id: 'c', type: 'doenca', description: '');
    expect(pressureLevel(gravada), 2);
    expect(pressureLevel(slider), 3);
    expect(pressureLevel(vazio), isNull);
  });

  test('maxSeveritySlider ignora JSON inválido e zero', () {
    expect(maxSeveritySlider('{'), isNull);
    expect(maxSeveritySlider('{"doenca":{"severidade":0}}'), isNull);
    expect(maxSeveritySlider('{"doenca":{"severidade":7}}'), 3);
  });
}
