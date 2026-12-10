import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_teste_execucao_lookup.dart';
import 'package:soloforte_app/modules/marketing/domain/avaliacao_teste_prefill.dart';

void main() {
  test('prefill copia talhão, área, foto e implementação', () {
    final prefill = AvaliacaoTestePrefill.fromOption(
      const TesteExecucaoOption(
        id: 'exec-1',
        drawingId: 'draw-1',
        label: 'Talhão Norte · 2,5 ha',
        talhao: 'Talhão Norte',
        implementacao: 'Dose 2 L/ha',
        fotoUrl: 'https://example.com/foto.jpg',
        areaHa: 2.5,
      ),
    );

    expect(prefill.execucaoId, 'exec-1');
    expect(prefill.drawingId, 'draw-1');
    expect(prefill.talhao, 'Talhão Norte');
    expect(prefill.areaHaText, '2.50');
    expect(prefill.fotoUrl, 'https://example.com/foto.jpg');
    expect(prefill.implementacao, 'Dose 2 L/ha');
  });

  test('prefill ignora texto vazio', () {
    final prefill = AvaliacaoTestePrefill.fromOption(
      const TesteExecucaoOption(
        id: 'exec-2',
        drawingId: 'draw-2',
        label: 'Teste',
        talhao: '  ',
        implementacao: '',
        areaHa: 3,
      ),
    );

    expect(prefill.talhao, isNull);
    expect(prefill.implementacao, isNull);
    expect(prefill.fotoUrl, isNull);
    expect(prefill.areaHaText, '3');
  });
}
