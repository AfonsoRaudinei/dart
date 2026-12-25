import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_series_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/domain/field_evolution_aggregate.dart';
import 'package:soloforte_app/core/domain/field_evolution_series.dart';
import 'package:soloforte_app/core/domain/occurrence_pressure.dart';
import 'package:soloforte_app/core/domain/soy_phenology.dart';

OccurrenceSummary _occ(
  String id,
  DateTime at, {
  String field = 'tal-1',
  String type = 'doenca',
  String? severity,
  String? metricas,
  String? stage,
  String? groupId,
}) {
  return OccurrenceSummary(
    id: id,
    type: type,
    description: '',
    registradaEm: at,
    severity: severity,
    metricasJson: metricas,
    estadioFenologico: stage,
    fieldId: field,
    groupId: groupId,
  );
}

NdviPointSummary _ndvi(DateTime day, double mean) => NdviPointSummary(
  imageDate: day,
  ndviMean: mean,
  ndviMin: 0.1,
  ndviMax: 0.9,
  source: 'sentinel',
);

final _period = EvolutionPeriod(
  start: DateTime(2026, 11, 1),
  end: DateTime(2026, 11, 30),
);

const _field = FieldSummary(
  id: 'tal-1',
  name: 'Talhão Norte',
  farmId: 'faz-1',
  crop: 'Soja',
);

void main() {
  group('EvolutionPeriod', () {
    test('fechado nos dois lados, por dia local', () {
      expect(_period.contains(DateTime(2026, 11, 1)), isTrue);
      expect(_period.contains(DateTime(2026, 11, 30, 23, 59)), isTrue);
      expect(_period.contains(DateTime(2026, 10, 31, 23, 59)), isFalse);
      expect(_period.contains(DateTime(2026, 12, 1)), isFalse);
      expect(_period.lengthDays, 30);
    });

    test('lastDays e previous têm o mesmo tamanho e encostam', () {
      final period = EvolutionPeriod.lastDays(
        7,
        end: DateTime(2026, 11, 30, 15),
      );
      expect(period.start, DateTime(2026, 11, 24));
      expect(period.end, DateTime(2026, 11, 30));
      final before = period.previous();
      expect(before.end, DateTime(2026, 11, 23));
      expect(before.lengthDays, 7);
    });

    test('fim antes do início é erro', () {
      expect(
        () => EvolutionPeriod(
          start: DateTime(2026, 11, 2),
          end: DateTime(2026, 11, 1),
        ),
        throwsArgumentError,
      );
    });
  });

  group('buildFieldEvolutionSeries', () {
    test('um ponto por dia: funde ocorrências e NDVI do mesmo dia', () {
      final series = buildFieldEvolutionSeries(
        period: _period,
        fields: const [_field],
        farms: const [FarmSummary(id: 'faz-1', clientId: 'c', name: 'Morro')],
        occurrences: [
          _occ('a', DateTime(2026, 11, 5, 8), severity: 'baixo'),
          _occ(
            'b',
            DateTime(2026, 11, 5, 17),
            metricas: '{"doenca":{"severidade":3}}',
          ),
          _occ('c', DateTime(2026, 11, 5, 9), type: 'insetos'),
        ],
        ndviByField: {
          'tal-1': [
            _ndvi(DateTime(2026, 11, 5), 0.61),
            _ndvi(DateTime(2026, 11, 9), 0.7),
          ],
        },
      ).single;

      expect(series.farmName, 'Morro');
      expect(series.points.map((p) => p.day), [
        DateTime(2026, 11, 5),
        DateTime(2026, 11, 9),
      ]);
      final day = series.points.first;
      expect(day.occurrenceIds, ['a', 'b', 'c']);
      expect(day.pestCounts, {PestKind.doenca: 2, PestKind.insetos: 1});
      expect(day.pressure, {PestKind.doenca: 3});
      expect(day.ndviMean, 0.61);
      final ndviOnly = series.points.last;
      expect(ndviOnly.hasOccurrence, isFalse);
      expect(ndviOnly.pressure, isEmpty);
      expect(ndviOnly.ndviMean, 0.7);
    });

    test('severidade gravada vence o slider', () {
      final point = buildFieldEvolutionSeries(
        period: _period,
        fields: const [_field],
        occurrences: [
          _occ(
            'a',
            DateTime(2026, 11, 5),
            severity: 'baixo',
            metricas: '{"doenca":{"severidade":3}}',
          ),
        ],
      ).single.points.single;

      expect(point.pressure, {PestKind.doenca: 1});
    });

    test('fora do período, sem talhão ou talhão desconhecido fica de fora', () {
      final result = buildFieldEvolutionSeries(
        period: _period,
        fields: const [_field],
        occurrences: [
          _occ('fora', DateTime(2026, 10, 31, 23)),
          _occ('sem', DateTime(2026, 11, 5), field: ''),
          _occ('outro', DateTime(2026, 11, 5), field: 'tal-x'),
        ],
        ndviByField: {
          'tal-1': [_ndvi(DateTime(2026, 12, 1), 0.5)],
        },
      );

      expect(result, isEmpty);
    });

    test('estádio do dia é o registro mais recente; ordem e DAE da soja', () {
      final field = FieldSummary(
        id: 'tal-1',
        name: 'Talhão Norte',
        farmId: 'faz-1',
        crop: 'soja',
        dataEmergencia: DateTime(2026, 10, 20),
      );
      final point = buildFieldEvolutionSeries(
        period: _period,
        fields: [field],
        occurrences: [
          _occ('a', DateTime(2026, 11, 10, 8), stage: 'V2'),
          _occ('b', DateTime(2026, 11, 10, 15), stage: 'V3 - 3ª Trifoliolada'),
          _occ('c', DateTime(2026, 11, 10, 12), stage: ''),
        ],
      ).single.points.single;

      expect(point.stageLabel, 'V3 - 3ª Trifoliolada');
      expect(point.stageOrder, soyEstadioIndexOf('V3'));
      expect(point.dae, 21);
      final expected = suggestedEstadioForDae(dae: 21, cultura: 'soja')!;
      expect(point.expectedStageCode, expected.code);
      expect(point.expectedStageOrder, kEstadios.indexOf(expected));
    });

    test('sem emergência, antes dela ou fora da soja: sem DAE nem ordem', () {
      const milho = FieldSummary(
        id: 'tal-2',
        name: 'Milho',
        farmId: 'faz-1',
        crop: 'Milho',
      );
      final tardia = FieldSummary(
        id: 'tal-1',
        name: 'Talhão Norte',
        farmId: 'faz-1',
        dataEmergencia: DateTime(2026, 11, 20),
      );
      final result = buildFieldEvolutionSeries(
        period: _period,
        fields: [tardia, milho],
        occurrences: [
          _occ('a', DateTime(2026, 11, 10), stage: 'V2'),
          _occ('b', DateTime(2026, 11, 10), field: 'tal-2', stage: 'V2'),
        ],
      );

      final soja = result.firstWhere((s) => s.fieldId == 'tal-1');
      expect(soja.points.single.dae, isNull);
      expect(soja.points.single.expectedStageCode, isNull);
      expect(soja.points.single.stageOrder, soyEstadioIndexOf('V2'));
      final outra = result.firstWhere((s) => s.fieldId == 'tal-2');
      expect(outra.isSoy, isFalse);
      expect(outra.points.single.stageOrder, isNull);
      expect(outra.points.single.stageLabel, 'V2');
    });

    test('trilha do pino só com 2+ registros, em ordem de data', () {
      final series = buildFieldEvolutionSeries(
        period: _period,
        fields: const [_field],
        occurrences: [
          _occ('p2', DateTime(2026, 11, 12), groupId: 'pin', severity: 'alto'),
          _occ('p1', DateTime(2026, 11, 3), groupId: 'pin', severity: 'baixo'),
          _occ('solo', DateTime(2026, 11, 4), groupId: 'outro'),
          _occ('sem', DateTime(2026, 11, 6)),
        ],
      ).single;

      expect(series.pins, hasLength(1));
      final pin = series.pins.single;
      expect(pin.groupId, 'pin');
      expect(pin.kind, PestKind.doenca);
      expect(pin.levels.map((l) => l.level), [1, 3]);
    });

    test('séries ordenadas pelo nome do talhão', () {
      const b = FieldSummary(id: 'b', name: 'beta', farmId: 'f');
      const a = FieldSummary(id: 'a', name: 'Alfa', farmId: 'f');
      final result = buildFieldEvolutionSeries(
        period: _period,
        fields: const [b, a],
        occurrences: [
          _occ('1', DateTime(2026, 11, 2), field: 'b'),
          _occ('2', DateTime(2026, 11, 2), field: 'a'),
        ],
      );
      expect(result.map((s) => s.fieldName), ['Alfa', 'beta']);
    });
  });

  group('weeklyPressure', () {
    test('cobre todas as semanas do período, com zero onde não houve', () {
      final series = buildFieldEvolutionSeries(
        period: _period,
        fields: const [_field],
        occurrences: [
          _occ('a', DateTime(2026, 11, 3), severity: 'medio'),
          _occ('b', DateTime(2026, 11, 4), type: 'insetos', severity: 'alto'),
          _occ('c', DateTime(2026, 11, 25)),
        ],
      ).single;

      final weeks = weeklyPressure(series);

      // 1/11/2026 é domingo: a primeira semana começa na segunda 26/10.
      expect(weeks.first.weekStart, DateTime(2026, 10, 26));
      expect(weeks.last.weekStart, DateTime(2026, 11, 30));
      expect(weeks, hasLength(6));
      final second = weeks[1];
      expect(second.weekStart, DateTime(2026, 11, 2));
      expect(second.counts, {PestKind.doenca: 1, PestKind.insetos: 1});
      expect(second.maxLevel, {PestKind.doenca: 2, PestKind.insetos: 3});
      expect(second.worstLevel, 3);
      expect(weeks[2].total, 0);
      expect(weeks[2].worstLevel, isNull);
      expect(weeks[4].counts, {PestKind.doenca: 1});
      expect(weeks[4].maxLevel, isEmpty);
    });
  });
}
