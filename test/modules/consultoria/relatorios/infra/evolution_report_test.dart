import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_series_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/domain/field_evolution_series.dart';
import 'package:soloforte_app/core/domain/occurrence_pressure.dart';
import 'package:soloforte_app/core/html_templates/combinado_html_renderer.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/infra/evolution_chapter_html.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/infra/evolution_report_data.dart';
import 'package:soloforte_app/modules/consultoria/relatorios/infra/evolution_svg_renderer.dart';

final _period = EvolutionPeriod(
  start: DateTime(2026, 11, 1),
  end: DateTime(2026, 11, 30),
);

FieldEvolutionSeries _series({
  String name = 'Talhão Norte',
  String? crop = 'Soja',
  DateTime? emergencia,
  List<EvolutionPoint> points = const [],
  List<PinTrack> pins = const [],
}) => FieldEvolutionSeries(
  fieldId: 'tal-1',
  fieldName: name,
  period: _period,
  points: points,
  crop: crop,
  emergencia: emergencia,
  pins: pins,
);

int _count(String html, String needle) => needle.allMatches(html).length;

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  group('EvolutionChapterKey', () {
    test('ida e volta: talhão e período', () {
      final key = EvolutionChapterKey(
        kind: EvolutionChapterKind.field,
        targetId: 'tal-1',
        period: _period,
      );
      expect(key.value, 'evolucao:tal-1:2026-11-01:2026-11-30');
      final back = EvolutionChapterKey.parse(key.value)!;
      expect(back.kind, EvolutionChapterKind.field);
      expect(back.targetId, 'tal-1');
      expect(back.period.start, DateTime(2026, 11, 1));
      expect(back.period.end, DateTime(2026, 11, 30));
    });

    test('pressão do cliente e id com dois-pontos', () {
      final back = EvolutionChapterKey.parse(
        'pressao:cli:42:2026-11-01:2026-11-30',
      )!;
      expect(back.kind, EvolutionChapterKind.pressure);
      expect(back.targetId, 'cli:42');
    });

    test('recusa chaves de outros capítulos e datas inválidas', () {
      for (final raw in [
        'visita:abc',
        'ocorrencia:x:y',
        'mkt:1',
        'evolucao:tal-1:2026-11-30',
        'evolucao::2026-11-01:2026-11-30',
        'evolucao:tal-1:2026-02-30:2026-03-01',
        'evolucao:tal-1:2026-12-01:2026-11-01',
      ]) {
        expect(EvolutionChapterKey.parse(raw), isNull, reason: raw);
      }
    });
  });

  group('EvolutionSvgRenderer', () {
    test('linha do tempo: NDVI em linha e ocorrência na cor do nível', () {
      final svg = EvolutionSvgRenderer.timeline(
        _series(
          points: [
            EvolutionPoint(day: DateTime(2026, 11, 3), ndviMean: 0.4),
            EvolutionPoint(
              day: DateTime(2026, 11, 10),
              ndviMean: 0.6,
              stageLabel: 'V4 - quarto nó',
              pressure: const {PestKind.doenca: 3},
              occurrenceIds: const ['o1'],
            ),
          ],
        ),
      );
      expect(svg, startsWith('<svg'));
      expect(svg, endsWith('</svg>'));
      expect(svg, contains('<polyline'));
      expect(svg, contains('stroke="#FF3B30"'));
      expect(svg, contains('>V4<'));
      expect(svg, isNot(contains('NaN')));
      expect(svg, isNot(contains('Infinity')));
    });

    test('escapa o nome do talhão', () {
      final svg = EvolutionSvgRenderer.timeline(
        _series(name: '<script>alert(1)</script>'),
      );
      expect(svg, isNot(contains('<script>')));
      expect(svg, contains('&lt;script&gt;'));
    });

    test('barras empilhadas: um retângulo por tipo com registro', () {
      final svg = EvolutionSvgRenderer.weeklyPressure([
        EvolutionWeek(
          weekStart: DateTime(2026, 11, 2),
          counts: const {PestKind.doenca: 2, PestKind.insetos: 1},
        ),
        EvolutionWeek(weekStart: DateTime(2026, 11, 9)),
      ]);
      expect(_count(svg, '<rect'), 2);
      expect(svg, contains('#E53935'));
      expect(svg, contains('#F59E0B'));
      expect(svg, isNot(contains('NaN')));
    });

    test('mapa de calor: semana vazia em cinza, nível alto em vermelho', () {
      final svg = EvolutionSvgRenderer.heatmap([
        (
          'Talhão Norte',
          [
            EvolutionWeek(
              weekStart: DateTime(2026, 11, 2),
              counts: const {PestKind.doenca: 1},
              maxLevel: const {PestKind.doenca: 3},
            ),
            EvolutionWeek(weekStart: DateTime(2026, 11, 9)),
          ],
        ),
      ]);
      expect(svg, contains('fill="#FF3B30"'));
      expect(svg, contains('fill="#E5E5EA"'));
      expect(svg, contains('Talhão Norte'));
    });

    test('ritmo: só soja, com emergência e estádio', () {
      expect(
        EvolutionSvgRenderer.rhythmMissingReason(_series(crop: 'Milho')),
        contains('só para soja'),
      );
      expect(
        EvolutionSvgRenderer.rhythmMissingReason(_series()),
        contains('emergência'),
      );
      final ready = _series(
        emergencia: DateTime(2026, 10, 20),
        points: [
          EvolutionPoint(
            day: DateTime(2026, 11, 5),
            stageOrder: 4,
            dae: 16,
            expectedStageOrder: 5,
          ),
          EvolutionPoint(
            day: DateTime(2026, 11, 20),
            stageOrder: 6,
            dae: 31,
            expectedStageOrder: 8,
          ),
        ],
      );
      expect(EvolutionSvgRenderer.rhythmMissingReason(ready), isNull);
      final svg = EvolutionSvgRenderer.rhythm(ready)!;
      expect(svg, contains('stroke-dasharray="5 4"'));
      expect(svg, contains('Dias após a emergência'));
    });
  });

  group('EvolutionChapterHtml', () {
    test('talhão sem série: texto do próximo passo, sem gráfico', () {
      final html = EvolutionChapterHtml.field(null, _period);
      expect(html, contains('01/11/2026 a 30/11/2026'));
      expect(html, isNot(contains('<svg')));
    });

    test('talhão sem NDVI avisa e mostra os pontos acompanhados', () {
      final html = EvolutionChapterHtml.field(
        _series(
          crop: 'Milho',
          points: [
            EvolutionPoint(
              day: DateTime(2026, 11, 10),
              occurrenceIds: const ['o1'],
            ),
          ],
          pins: [
            PinTrack(
              groupId: 'g1',
              kind: PestKind.insetos,
              levels: [
                PinLevel(at: DateTime(2026, 11, 3), level: 1),
                PinLevel(at: DateTime(2026, 11, 10), level: 3),
              ],
            ),
          ],
        ),
        _period,
      );
      expect(html, contains('Sem imagem NDVI'));
      expect(html, contains('Pontos acompanhados'));
      expect(html, contains('03/11/2026: Baixo → 10/11/2026: Alto'));
      expect(html, contains('Ritmo da safra só para soja.'));
    });

    test('pressão sem pragas não desenha barras', () {
      final html = EvolutionChapterHtml.pressure(
        EvolutionReportData(period: _period, series: [_series()]),
      );
      expect(html, contains('Nenhuma praga'));
      expect(html, isNot(contains('<svg')));
    });
  });

  group('loadEvolutionReportData', () {
    test(
      'mesma regra do Resumo: talhão do cliente, pino e NDVI do cache',
      () async {
        final ndvi = _Ndvi();
        final data = await loadEvolutionReportData(
          occurrences: _Occurrences(),
          fields: _Fields(),
          farms: _Farms(),
          ndvi: ndvi,
          clientId: 'c1',
          period: _period,
        );
        expect(data.series.map((s) => s.fieldName), ['Talhão A']);
        final a = data.seriesFor('a')!;
        expect(a.hasNdvi, isTrue);
        expect(a.points.where((p) => p.hasOccurrence), hasLength(2));
        expect(data.currentTotals[PestKind.doenca], 2);
        expect(data.previousTotals[PestKind.doenca], 1);
        expect(ndvi.asked.keys, containsAll(['a', 'b']));
        expect(ndvi.asked['a'], (_period.start, _period.end));
      },
    );

    test('um talhão só e NDVI com falha não derruba a série', () async {
      final data = await loadEvolutionReportData(
        occurrences: _Occurrences(),
        fields: _Fields(),
        farms: _Farms(),
        ndvi: _Ndvi(throws: true),
        clientId: 'c1',
        period: _period,
        onlyFieldId: 'a',
      );
      expect(data.series, hasLength(1));
      expect(data.series.single.hasNdvi, isFalse);
    });
  });

  test('combinado: rótulos e ordem dos capítulos de evolução', () {
    expect(CombinadoHtmlRenderer.kindLabel('evolucao'), 'Evolução do talhão');
    expect(CombinadoHtmlRenderer.kindLabel('pressao'), 'Pressão de pragas');
    expect(
      CombinadoHtmlRenderer.kindRank('ocorrencia'),
      lessThan(CombinadoHtmlRenderer.kindRank('pressao')),
    );
    expect(
      CombinadoHtmlRenderer.kindRank('pressao'),
      lessThan(CombinadoHtmlRenderer.kindRank('evolucao')),
    );
  });
}

class _Occurrences implements IOccurrenceRead {
  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async {
    OccurrenceSummary occ(
      String id,
      DateTime at, {
      String? field = 'a',
      double? lat,
      double? lng,
    }) => OccurrenceSummary(
      id: id,
      type: 'doenca',
      description: '',
      registradaEm: at,
      fieldId: field,
      lat: lat,
      lng: lng,
      severity: 'medio',
    );
    return [
      occ('o1', DateTime(2026, 11, 10)),
      // Sem talhão, mas o pino cai dentro do Talhão A.
      occ('o2', DateTime(2026, 11, 20), field: null, lat: -15.2, lng: -47.1),
      occ('o3', DateTime(2026, 10, 15)),
    ];
  }

  @override
  Future<List<OccurrenceSummary>> getBySessionId(String sessionId) async =>
      const [];

  @override
  Future<List<OccurrenceSummary>> getAuthorizedBySessionId(
    String sessionId,
    Set<String> authorizedClientIds,
  ) async => const [];
}

class _Fields implements IFieldLookup {
  @override
  Future<List<FieldSummary>> listAll() async => const [
    FieldSummary(
      id: 'a',
      name: 'Talhão A',
      farmId: 'f1',
      crop: 'Soja',
      geometry:
          '{"type":"Polygon","coordinates":[[[-47.2,-15.3],[-47.0,-15.3],'
          '[-47.0,-15.1],[-47.2,-15.1],[-47.2,-15.3]]]}',
    ),
    FieldSummary(id: 'b', name: 'Talhão B', farmId: 'f1'),
    FieldSummary(id: 'x', name: 'Vizinho', farmId: 'f9', clientId: 'c2'),
  ];

  @override
  Future<FieldSummary?> findById(String fieldId) async => null;

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];
}

class _Farms implements IFarmLookup {
  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async => const [
    FarmSummary(id: 'f1', clientId: 'c1', name: 'Fazenda Norte'),
  ];

  @override
  Future<FarmSummary?> findById(String farmId) async => null;

  @override
  Future<void> saveFarm({
    required String clientId,
    required String farmId,
    required String name,
    required String city,
    required String state,
    required double areaHa,
  }) async {}
}

class _Ndvi implements INdviSeriesLookup {
  _Ndvi({this.throws = false});

  final bool throws;
  final asked = <String, (DateTime?, DateTime?)>{};

  @override
  Future<List<NdviPointSummary>> getSeries(
    String fieldId, {
    DateTime? from,
    DateTime? to,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    asked[fieldId] = (from, to);
    if (throws) throw Exception('cache');
    if (fieldId != 'a') return const [];
    return [
      NdviPointSummary(
        imageDate: DateTime(2026, 11, 12),
        ndviMean: 0.64,
        ndviMin: 0.2,
        ndviMax: 0.9,
        source: 'sentinel',
      ),
    ];
  }
}
