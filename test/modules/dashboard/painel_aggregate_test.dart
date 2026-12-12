import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup.dart';
import 'package:soloforte_app/core/domain/map_models.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_aggregate.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_models.dart';

void main() {
  final now = DateTime.utc(2026, 6, 1, 12);
  final window = PainelWindow.ending(now);

  OccurrenceSummary occurrence({
    required String id,
    required String type,
    DateTime? at,
    String? fieldId,
    String? metricasJson,
    String? estadio,
    String? recomendacaoAcao,
  }) {
    return OccurrenceSummary(
      id: id,
      type: type,
      description: '',
      registradaEm: at,
      fieldId: fieldId,
      metricasJson: metricasJson,
      estadioFenologico: estadio,
      categoria: type,
      recomendacaoAcao: recomendacaoAcao,
    );
  }

  FieldSummary field(String id, String name) {
    return FieldSummary(
      id: id,
      name: name,
      farmId: 'farm-1',
      bbox: const [-47.1, -15.2, -47.0, -15.1],
    );
  }

  VisitSessionSummary visit({
    required String id,
    required String status,
    required DateTime start,
    DateTime? end,
    String? areaId,
    String? activityType,
  }) {
    return VisitSessionSummary(
      id: id,
      producerId: 'prod-1',
      status: status,
      startTime: start,
      endTime: end,
      areaId: areaId,
      activityType: activityType,
    );
  }

  PainelSnapshot build({
    List<OccurrenceSummary>? occurrences = const [],
    List<FieldSummary>? fields = const [],
    List<VisitSessionSummary>? visits = const [],
    Object? occurrenceError,
    Object? fieldError,
    Object? visitError,
  }) {
    return buildPainelSnapshot(
      window: window,
      occurrences: occurrences,
      fields: fields,
      farms: const [
        FarmSummary(id: 'farm-1', clientId: 'c1', name: 'Fazenda Norte'),
      ],
      visits: visits,
      occurrenceError: occurrenceError,
      fieldError: fieldError,
      visitError: visitError,
    );
  }

  test(
    'cenário feliz agrega praga, estádio, visita, dano e talhão sem visita',
    () {
      final snapshot = build(
        occurrences: [
          occurrence(
            id: 'd1',
            type: 'doenca',
            at: now.subtract(const Duration(days: 3)),
            fieldId: 'a',
            metricasJson: '{"folha":{"severidade":3,"incidencia":1}}',
            estadio: 'R5',
          ),
          occurrence(
            id: 'i1',
            type: 'pragas',
            at: now.subtract(const Duration(days: 4)),
            fieldId: 'b',
          ),
        ],
        fields: [
          field('a', 'Talhão A'),
          field('b', 'Talhão B'),
          field('c', 'Talhão C'),
        ],
        visits: [
          visit(
            id: 'v1',
            status: 'finished',
            start: now.subtract(const Duration(days: 2)),
            end: now.subtract(const Duration(days: 1)),
            areaId: 'b',
            activityType: 'visitaTecnica',
          ),
        ],
      );

      expect(snapshot.pestsByField.map((row) => row.name), [
        'Talhão A',
        'Talhão B',
      ]);
      expect(snapshot.evolution.single.stage, 'R5');
      expect(snapshot.evolution.single.ndviMean, isNull);
      expect(snapshot.visitLines.single.label, 'Visita técnica');
      expect(snapshot.visitLines.single.fieldName, 'Talhão B');
      expect(
        snapshot.visitLines.single.end,
        now.subtract(const Duration(days: 1)),
      );
      expect(snapshot.pests.map((pest) => pest.kind), [
        PestKind.doenca,
        PestKind.insetos,
      ]);
      expect(snapshot.pests.first.alto, 1);
      expect(snapshot.pests.last.semNivel, 1);
      expect(snapshot.stages.single.label, 'R5');
      expect(snapshot.visits.single.label, 'Visita técnica');
      expect(snapshot.visitsEncerradas, 1);
      expect(snapshot.comDano.single.id, 'a');
      expect(snapshot.comDano.single.detail, 'Alto · Doença');
      expect(snapshot.comDano.single.farmName, 'Fazenda Norte');
      expect(snapshot.comDano.single.focus!.lat, closeTo(-15.15, 0.001));
      expect(snapshot.semVisita.map((row) => row.id), ['a', 'c']);
      expect(snapshot.camadas.map((row) => row.layer), LayerType.values);
      expect(snapshot.talhoes, 3);
    },
  );

  test('fonte vazia não inventa praga, dano nem visita', () {
    final snapshot = build(fields: [field('a', 'Talhão A')]);

    expect(snapshot.pests, isEmpty);
    expect(snapshot.stages, isEmpty);
    expect(snapshot.visits, isEmpty);
    expect(snapshot.comDano, isEmpty);
    expect(snapshot.semVisita.single.id, 'a');
    expect(snapshot.occurrenceError, isNull);
  });

  test('talhão sem visita no período continua na lista', () {
    final snapshot = build(
      fields: [field('a', 'Talhão A')],
      visits: [
        visit(
          id: 'old',
          status: 'finished',
          start: now.subtract(const Duration(days: 45)),
          end: now.subtract(const Duration(days: 44)),
          areaId: 'a',
        ),
      ],
    );

    expect(snapshot.semVisita.single.id, 'a');
    expect(snapshot.visits, isEmpty);
  });

  test('visita sem talhão permanece na lista', () {
    final snapshot = build(
      visits: [
        visit(
          id: 'v-sem',
          status: 'finished',
          start: now.subtract(const Duration(days: 1)),
        ),
      ],
    );

    expect(snapshot.visitLines.single.fieldName, 'Sem talhão');
  });

  test('visita ativa antiga ainda marca o talhão como visitado', () {
    final snapshot = build(
      fields: [field('a', 'Talhão A')],
      visits: [
        visit(
          id: 'live',
          status: 'active',
          start: now.subtract(const Duration(days: 120)),
          areaId: 'a',
        ),
      ],
    );

    expect(snapshot.semVisita, isEmpty);
    expect(snapshot.visitsEmCampo, 1);
  });

  test('sem nível de dano não entra em áreas com dano', () {
    final snapshot = build(
      occurrences: [
        occurrence(
          id: 'd1',
          type: 'Doença',
          at: now.subtract(const Duration(days: 1)),
          fieldId: 'a',
          metricasJson: '{"folha":{"severidade":0}}',
        ),
        occurrence(
          id: 'd2',
          type: 'doenca',
          at: now.subtract(const Duration(days: 1)),
          fieldId: 'a',
          metricasJson: '{"folha":{"severidade":1}}',
        ),
        occurrence(
          id: 'p1',
          type: 'plantio',
          at: now.subtract(const Duration(days: 1)),
          fieldId: 'a',
          recomendacaoAcao: 'aplicar fungicida',
        ),
      ],
      fields: [field('a', 'Talhão A')],
    );

    expect(snapshot.pests.single.kind, PestKind.doenca);
    expect(snapshot.pests.single.semNivel, 1);
    expect(snapshot.pests.single.baixo, 1);
    expect(snapshot.comDano, isEmpty);
    expect(pestKindOf('plantio'), isNull);
    expect(pestKindOf('aplicacao'), isNull);
  });

  test('ocorrência fora da janela ou sem data fica de fora', () {
    final snapshot = build(
      occurrences: [
        occurrence(
          id: 'old',
          type: 'insetos',
          at: now.subtract(const Duration(days: 31)),
          fieldId: 'a',
          metricasJson: '{"folha":{"severidade":3}}',
        ),
        occurrence(
          id: 'nodate',
          type: 'daninhas',
          fieldId: 'a',
          metricasJson: '{"folha":{"incidencia":2}}',
        ),
      ],
      fields: [field('a', 'Talhão A')],
    );

    expect(snapshot.pests, isEmpty);
    expect(snapshot.comDano, isEmpty);
  });

  test('visita sem talhão não tira ninguém da lista de sem visita', () {
    final snapshot = build(
      fields: [field('a', 'Talhão A')],
      visits: [
        visit(
          id: 'v1',
          status: 'finished',
          start: now.subtract(const Duration(days: 1)),
        ),
      ],
    );

    expect(snapshot.visits.single.label, 'Visita');
    expect(snapshot.semVisita.single.id, 'a');
  });

  test('erro de fonte não vira contagem zero silenciosa', () {
    final snapshot = build(
      occurrences: null,
      fields: null,
      visits: null,
      occurrenceError: Exception('ocorrências'),
      fieldError: Exception('talhões'),
      visitError: Exception('visitas'),
    );

    expect(snapshot.pests, isEmpty);
    expect(snapshot.comDano, isEmpty);
    expect(snapshot.semVisita, isEmpty);
    expect(snapshot.hasError, isTrue);
  });

  test('estáio usa a imagem NDVI do talhão, sem série', () {
    final snapshot = buildPainelSnapshot(
      window: window,
      occurrences: [
        occurrence(
          id: 'd1',
          type: 'doenca',
          at: now.subtract(const Duration(days: 2)),
          fieldId: 'a',
          estadio: 'V4',
        ),
      ],
      fields: [field('a', 'Talhão A')],
      farms: const [
        FarmSummary(id: 'farm-1', clientId: 'c1', name: 'Fazenda Norte'),
      ],
      visits: const [],
      ndviByField: {
        'a': FieldNdvi(imageDate: now, ndviMean: 0.72),
      },
    );

    expect(snapshot.evolution.single.ndviMean, 0.72);
    expect(snapshot.evolution.single.stage, 'V4');
  });

  test('severity alto entra na pressão do talhão sem slider', () {
    final snapshot = build(
      occurrences: [
        OccurrenceSummary(
          id: 's1',
          type: 'insetos',
          description: '',
          registradaEm: now.subtract(const Duration(days: 1)),
          fieldId: 'a',
          categoria: 'insetos',
          severity: 'alto',
        ),
      ],
      fields: [field('a', 'Talhão A')],
    );

    expect(snapshot.pestsByField.single.alto, 1);
    expect(snapshot.comDano, isEmpty);
  });

  test('centro do bbox ignora valores inválidos', () {
    expect(focusFromBbox(const [0, 0, 0, 0]), isNull);
    expect(
      focusFromBbox(const [-47.1, -15.2, -47.0, -15.1])!.lng,
      closeTo(-47.05, 0.001),
    );
  });
}
