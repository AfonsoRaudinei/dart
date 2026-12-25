import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/domain/soy_phenology.dart';

void main() {
  group('soyCalendarAgeDays', () {
    final today = DateTime(2026, 3, 21);

    test('data ausente ou futura não conta', () {
      expect(soyCalendarAgeDays(null, today), isNull);
      expect(soyCalendarAgeDays(DateTime(2026, 3, 22), today), isNull);
    });

    test('mesmo dia é zero e vinte dias depois é vinte', () {
      expect(soyCalendarAgeDays(DateTime(2026, 3, 21, 18), today), 0);
      expect(soyCalendarAgeDays(DateTime(2026, 3, 1), today), 20);
    });
  });

  group('suggestedEstadioForDae', () {
    test('escolhe o maior dap menor ou igual ao DAE', () {
      expect(suggestedEstadioForDae(dae: 0)?.code, 'VE');
      expect(suggestedEstadioForDae(dae: 20, cultura: 'Soja')?.code, 'V4');
      expect(suggestedEstadioForDae(dae: 25)?.code, 'V5');
      expect(suggestedEstadioForDae(dae: 100)?.code, 'R5.1');
    });

    test('cultura que não é soja não sugere estádio', () {
      expect(suggestedEstadioForDae(dae: 20, cultura: 'Milho'), isNull);
      expect(suggestedEstadioForDae(dae: null), isNull);
      expect(suggestedEstadioForDae(dae: -1), isNull);
    });
  });

  group('approximateSoyHarvestDate', () {
    test('soma o ciclo à emergência', () {
      final harvest = approximateSoyHarvestDate(
        dataEmergenciaIso: '2026-01-10',
        dataPlantioIso: '2026-01-01',
        cicloDias: 120,
      );
      expect(harvest, DateTime(2026, 5, 10));
    });

    test('sem emergência usa a data de plantio', () {
      final harvest = approximateSoyHarvestDate(
        dataEmergenciaIso: null,
        dataPlantioIso: '2026-01-01',
        cicloDias: 10,
      );
      expect(harvest, DateTime(2026, 1, 11));
    });

    test('sem ciclo ou sem data não inventa colheita', () {
      expect(
        approximateSoyHarvestDate(
          dataEmergenciaIso: '2026-01-10',
          dataPlantioIso: '2026-01-01',
          cicloDias: null,
        ),
        isNull,
      );
      expect(
        approximateSoyHarvestDate(
          dataEmergenciaIso: '2026-01-10',
          dataPlantioIso: '2026-01-01',
          cicloDias: -1,
        ),
        isNull,
      );
      expect(
        approximateSoyHarvestDate(
          dataEmergenciaIso: null,
          dataPlantioIso: null,
          cicloDias: 110,
        ),
        isNull,
      );
    });
  });

  group('soyEstadioIndexOf (ADR-084)', () {
    int idx(String code) => kEstadios.indexWhere((e) => e.code == code);

    test('casa código, nome completo e variações de escrita', () {
      expect(soyEstadioIndexOf('V4'), idx('V4'));
      expect(soyEstadioIndexOf('v4'), idx('V4'));
      expect(soyEstadioIndexOf(' V 4 '), idx('V4'));
      expect(soyEstadioIndexOf('V4 - 4ª Trifoliolada'), idx('V4'));
      expect(soyEstadioIndexOf('VE - Emergência'), 0);
      expect(soyEstadioIndexOf('R5.1'), idx('R5.1'));
      expect(soyEstadioIndexOf('R5,1'), idx('R5.1'));
      expect(soyEstadioIndexOf('R8 - Maturação Plena'), kEstadios.length - 1);
    });

    test('fora da tabela ou texto livre devolve null', () {
      expect(soyEstadioIndexOf(null), isNull);
      expect(soyEstadioIndexOf(''), isNull);
      expect(soyEstadioIndexOf('V7'), isNull);
      expect(soyEstadioIndexOf('V10'), isNull);
      expect(soyEstadioIndexOf('R5'), isNull);
      expect(soyEstadioIndexOf('florescendo'), isNull);
    });

    test('ordem segue a lista, não o dap', () {
      expect(soyEstadioIndexOf('R5.5')!, lessThan(soyEstadioIndexOf('R6')!));
      expect(soyEstadioIndexOf('V5')!, lessThan(soyEstadioIndexOf('R1')!));
    });
  });
}
