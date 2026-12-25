import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_series_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/domain/field_evolution_aggregate.dart';
import 'package:soloforte_app/core/domain/field_evolution_series.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_evolution.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_evolution_loader.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_models.dart';

final _now = DateTime(2026, 12, 20, 10);

void main() {
  Future<PainelEvolution> load({
    PainelPeriodOption option = PainelPeriodOption.d30,
    IClientLookup? clients,
    IOccurrenceRead? occurrences,
    IFieldLookup? fields,
    INdviSeriesLookup? ndvi,
    String clientId = 'c1',
  }) {
    return loadPainelEvolution(
      clients: clients ?? _Clients(),
      occurrences: occurrences ?? _Occurrences(),
      fields: fields ?? _Fields(),
      farms: _Farms(),
      ndvi: ndvi,
      clientId: clientId,
      option: option,
      now: _now,
    );
  }

  test(
    '30 dias: série dos talhões do cliente e totais contra o anterior',
    () async {
      final evolution = await load(ndvi: _Ndvi());

      expect(evolution.option, PainelPeriodOption.d30);
      expect(evolution.period.start, DateTime(2026, 11, 21));
      expect(evolution.period.end, DateTime(2026, 12, 20));
      expect(evolution.series.map((s) => s.fieldName), ['Talhão A']);
      final series = evolution.series.single;
      expect(series.farmName, 'Fazenda Norte');
      expect(series.emergencia, DateTime(2026, 10, 25));
      expect(series.points.where((p) => p.ndviMean != null), hasLength(1));
      expect(evolution.currentTotals, {PestKind.doenca: 2});
      expect(evolution.previousTotals, {
        PestKind.doenca: 1,
        PestKind.insetos: 1,
      });
      expect(evolution.focusByField.keys, contains('a'));
      expect(evolution.ndviUnavailable, isFalse);
      expect(evolution.hasError, isFalse);
    },
  );

  test('7 dias deixa de fora o que veio antes', () async {
    final evolution = await load(option: PainelPeriodOption.d7);

    expect(evolution.period.start, DateTime(2026, 12, 14));
    expect(evolution.currentTotals, {PestKind.doenca: 1});
  });

  test('safra começa no plantio mais antigo do cliente', () async {
    final evolution = await load(option: PainelPeriodOption.safra);

    expect(evolution.option, PainelPeriodOption.safra);
    expect(evolution.safraStart, DateTime(2026, 10, 15));
    expect(evolution.period.start, DateTime(2026, 10, 15));
    expect(evolution.currentTotals, {PestKind.doenca: 3, PestKind.insetos: 1});
  });

  test('safra sem plantio cai em 30 dias', () async {
    final evolution = await load(
      option: PainelPeriodOption.safra,
      fields: _Fields(withPlantio: false),
    );

    expect(evolution.safraAvailable, isFalse);
    expect(evolution.option, PainelPeriodOption.d30);
    expect(evolution.period.lengthDays, 30);
  });

  test(
    'sem NDVI ou com falha no cache, a série segue com as ocorrências',
    () async {
      final withoutAdapter = await load();
      expect(withoutAdapter.ndviUnavailable, isTrue);
      expect(withoutAdapter.series.single.hasNdvi, isFalse);

      final failing = await load(ndvi: _Ndvi(throws: true));
      expect(failing.ndviUnavailable, isTrue);
      expect(failing.series.single.points, isNotEmpty);
    },
  );

  test('NDVI pede o período e lê todos os talhões do cliente', () async {
    final ndvi = _Ndvi();
    await load(ndvi: ndvi);

    expect(ndvi.asked.keys, {'a', 'b'});
    expect(ndvi.asked['a'], (DateTime(2026, 11, 21), DateTime(2026, 12, 20)));
  });

  test('falha de ocorrências vira erro sem derrubar o NDVI', () async {
    final evolution = await load(
      occurrences: _Occurrences(throws: true),
      ndvi: _Ndvi(),
    );

    expect(evolution.occurrenceError, isNotNull);
    expect(evolution.series.single.hasNdvi, isTrue);
    expect(evolution.currentTotals, isEmpty);
  });

  test('cliente desconhecido ou falha de clientes', () async {
    final unknown = await load(clientId: 'zz');
    expect(unknown.series, isEmpty);
    expect(unknown.hasError, isFalse);

    final broken = await load(clients: _Clients(throws: true));
    expect(broken.occurrenceError, isNotNull);
  });

  test('mergeEvolutionWeeks soma contagens e guarda o pior nível', () {
    final w = DateTime(2026, 11, 30);
    final merged = mergeEvolutionWeeks([
      [
        EvolutionWeek(
          weekStart: w,
          counts: const {PestKind.doenca: 1},
          maxLevel: const {PestKind.doenca: 1},
        ),
      ],
      [
        EvolutionWeek(
          weekStart: w,
          counts: const {PestKind.doenca: 2, PestKind.insetos: 1},
          maxLevel: const {PestKind.doenca: 3},
        ),
      ],
    ]);

    expect(merged.single.counts, {PestKind.doenca: 3, PestKind.insetos: 1});
    expect(merged.single.maxLevel, {PestKind.doenca: 3});
  });
}

class _Clients implements IClientLookup {
  _Clients({this.throws = false});

  final bool throws;

  @override
  Future<List<ClientSummary>> listAtivos() async {
    if (throws) throw Exception('sem banco');
    return const [ClientSummary(id: 'c1', name: 'Ana', active: true)];
  }

  @override
  Future<ClientSummary?> findById(String id) async => null;
}

class _Occurrences implements IOccurrenceRead {
  _Occurrences({this.throws = false});

  final bool throws;

  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async {
    if (throws) throw Exception('sem banco');
    OccurrenceSummary occ(String id, DateTime at, {String type = 'doenca'}) =>
        OccurrenceSummary(
          id: id,
          type: type,
          description: '',
          registradaEm: at,
          fieldId: 'a',
          severity: 'medio',
          estadioFenologico: 'V4',
        );
    return [
      occ('o1', DateTime(2026, 12, 18)),
      occ('o2', DateTime(2026, 12, 2)),
      occ('o3', DateTime(2026, 11, 10)),
      occ('o4', DateTime(2026, 11, 12), type: 'insetos'),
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
  _Fields({this.withPlantio = true});

  final bool withPlantio;

  @override
  Future<List<FieldSummary>> listAll() async => [
    FieldSummary(
      id: 'a',
      name: 'Talhão A',
      farmId: 'f1',
      crop: 'Soja',
      bbox: const [-47.2, -15.3, -47.0, -15.1],
      dataPlantio: withPlantio ? DateTime(2026, 10, 15) : null,
      dataEmergencia: DateTime(2026, 10, 25),
    ),
    FieldSummary(
      id: 'b',
      name: 'Talhão B',
      farmId: 'f1',
      dataPlantio: withPlantio ? DateTime(2027, 1, 5) : null,
    ),
    const FieldSummary(id: 'x', name: 'Vizinho', farmId: 'f9', clientId: 'c2'),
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
        imageDate: DateTime(2026, 12, 10),
        ndviMean: 0.64,
        ndviMin: 0.2,
        ndviMax: 0.9,
        source: 'sentinel',
      ),
    ];
  }
}
