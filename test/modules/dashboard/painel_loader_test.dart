import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_latest_lookup.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup.dart';
import 'package:soloforte_app/core/contracts/ndvi_latest_summary.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_loader.dart';

void main() {
  final now = DateTime.utc(2026, 6, 1, 12);

  test('fakes entregam praga e talhão sem visita', () async {
    final snapshot = await loadPainelSnapshot(
      clients: _FakeClients(),
      occurrences: _FakeOccurrences(),
      fields: _FakeFields(),
      farms: _FakeFarms(),
      visits: _FakeVisits(now),
      clientId: 'c1',
      now: now,
    );

    expect(snapshot.pests.single.label, 'Doença');
    expect(snapshot.pests.single.total, 1);
    expect(snapshot.comDano.single.name, 'Talhão A');
    expect(snapshot.comDano.single.farmName, 'Fazenda Norte');
    expect(snapshot.semVisita.single.name, 'Talhão B');
    expect(snapshot.visits.single.total, 1);
    expect(snapshot.occurrenceError, isNull);
  });

  test('sem fazenda no lookup não inventa nome na linha do talhão', () async {
    final snapshot = await loadPainelSnapshot(
      clients: _FakeClients(),
      occurrences: _FakeOccurrences(),
      fields: _FakeFields(),
      farms: _FakeFarms(empty: true),
      visits: _FakeVisits(now),
      clientId: 'c1',
      now: now,
    );

    expect(snapshot.comDano.single.name, 'Talhão A');
    expect(snapshot.comDano.single.farmName, isNull);
  });

  test('falha de ocorrência não zera o que as visitas já entregaram', () async {
    final snapshot = await loadPainelSnapshot(
      clients: _FakeClients(),
      occurrences: _FakeOccurrences(throwOnRead: true),
      fields: _FakeFields(),
      farms: _FakeFarms(),
      visits: _FakeVisits(now),
      clientId: 'c1',
      now: now,
    );

    expect(snapshot.occurrenceError, isNotNull);
    expect(snapshot.pests, isEmpty);
    expect(snapshot.comDano, isEmpty);
    expect(snapshot.visits, isNotEmpty);
    expect(snapshot.semVisita, isNotEmpty);
  });

  test('falha de clientes impede a leitura de ocorrências', () async {
    final snapshot = await loadPainelSnapshot(
      clients: _FakeClients(throwOnRead: true),
      occurrences: _FakeOccurrences(),
      fields: _FakeFields(),
      farms: _FakeFarms(),
      visits: _FakeVisits(now),
      clientId: 'c1',
      now: now,
    );

    expect(snapshot.occurrenceError, isNotNull);
    expect(snapshot.pests, isEmpty);
    expect(snapshot.fieldError, isNull);
  });

  test('sem cliente não soma a carteira', () async {
    final snapshot = await loadPainelSnapshot(
      clients: _FakeClients(),
      occurrences: _FakeOccurrences(throwOnRead: true),
      fields: _FakeFields(),
      farms: _FakeFarms(),
      visits: _FakeVisits(now),
      now: now,
    );

    expect(snapshot.clientId, isNull);
    expect(snapshot.clients.single.name, 'Ana');
    expect(snapshot.pests, isEmpty);
    expect(snapshot.occurrenceError, isNull);
  });

  test('ocorrência sem talhão entra pelo pino, no menor desenho', () async {
    final snapshot = await loadPainelSnapshot(
      clients: _FakeClients(),
      occurrences: _PinOccurrences(),
      fields: _DrawnFields(),
      farms: _FakeFarms(empty: true),
      visits: _FakeVisits(now),
      clientId: 'c1',
      now: now,
    );

    expect(snapshot.talhoes, 2);
    expect(snapshot.comDano.single.name, 'Pivô');
    expect(snapshot.pestsByField.map((r) => r.name), ['Pivô', 'Sem talhão']);
  });

  test('NDVI consulta todos os talhões, poucos de cada vez', () async {
    final ndvi = _CountingNdvi();
    await loadPainelSnapshot(
      clients: _FakeClients(),
      occurrences: _StagedOccurrences(),
      fields: _FakeFields(),
      farms: _FakeFarms(),
      visits: _FakeVisits(now),
      ndvi: ndvi,
      clientId: 'c1',
      now: now,
    );

    expect(ndvi.asked, {for (var i = 0; i < 10; i++) 'f$i'});
    expect(ndvi.peak, kPainelNdviConcurrency);
  });
}

/// Dez talhões com estádio. Nos pares não há imagem e o `f3` falha.
class _StagedOccurrences extends _FakeOccurrences {
  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async => [
    for (var i = 0; i < 10; i++)
      OccurrenceSummary(
        id: 'o$i',
        type: 'doenca',
        description: '',
        registradaEm: DateTime.utc(2026, 5, 20),
        fieldId: 'f$i',
        estadioFenologico: 'R3',
      ),
  ];
}

class _CountingNdvi implements INdviLatestLookup {
  final asked = <String>{};
  int peak = 0;
  int _running = 0;

  @override
  Future<NdviLatestSummary?> getLatest(
    String fieldId, {
    String? imageDate,
    DateTime? onOrBefore,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    asked.add(fieldId);
    _running++;
    if (_running > peak) peak = _running;
    await Future<void>.delayed(Duration.zero);
    _running--;
    if (fieldId == 'f3') throw Exception('sem rede');
    return null;
  }
}

/// Pino `o1` dentro dos dois desenhos do cliente; `o2` só no de outro cliente.
class _PinOccurrences extends _FakeOccurrences {
  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async {
    OccurrenceSummary pin(String id, double lat, double lng) =>
        OccurrenceSummary(
          id: id,
          type: 'doenca',
          description: '',
          lat: lat,
          lng: lng,
          registradaEm: DateTime.utc(2026, 5, 20),
          metricasJson: '{"folha":{"severidade":2}}',
        );
    return [pin('o1', 0.5, 0.5), pin('o2', 5.5, 5.5)];
  }
}

class _DrawnFields extends _FakeFields {
  static FieldSummary _square(
    String id,
    String name,
    String client,
    double from,
    double to,
    double areaHa,
  ) => FieldSummary(
    id: id,
    name: name,
    farmId: '',
    clientId: client,
    areaHa: areaHa,
    geometry:
        '{"type":"Polygon","coordinates":[[[$from,$from],[$to,$from],'
        '[$to,$to],[$from,$to],[$from,$from]]]}',
  );

  @override
  Future<List<FieldSummary>> listAll() async => [
    _square('g', 'Gleba', 'c1', 0, 2, 100),
    _square('p', 'Pivô', 'c1', 0, 1, 25),
    _square('x', 'Vizinho', 'c2', 5, 6, 10),
  ];
}

class _FakeClients implements IClientLookup {
  _FakeClients({this.throwOnRead = false});

  final bool throwOnRead;

  @override
  Future<ClientSummary?> findById(String id) async => null;

  @override
  Future<List<ClientSummary>> listAtivos() async {
    if (throwOnRead) throw Exception('clientes indisponíveis');
    return const [ClientSummary(id: 'c1', name: 'Ana', active: true)];
  }
}

class _FakeOccurrences implements IOccurrenceRead {
  _FakeOccurrences({this.throwOnRead = false});

  final bool throwOnRead;

  @override
  Future<List<OccurrenceSummary>> getAuthorizedBySessionId(
    String sessionId,
    Set<String> authorizedClientIds,
  ) async {
    return const [];
  }

  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async {
    if (throwOnRead) throw Exception('ocorrências indisponíveis');
    return [
      OccurrenceSummary(
        id: 'o1',
        type: 'doenca',
        description: '',
        registradaEm: DateTime.utc(2026, 5, 20),
        fieldId: 'a',
        categoria: 'doenca',
        metricasJson: '{"folha":{"severidade":2}}',
      ),
      OccurrenceSummary(
        id: 'o1',
        type: 'doenca',
        description: '',
        registradaEm: DateTime.utc(2026, 5, 20),
        fieldId: 'a',
        categoria: 'doenca',
        metricasJson: '{"folha":{"severidade":2}}',
      ),
    ];
  }

  @override
  Future<List<OccurrenceSummary>> getBySessionId(String sessionId) async {
    return const [];
  }
}

class _FakeFields implements IFieldLookup {
  @override
  Future<FieldSummary?> findById(String fieldId) async => null;

  @override
  Future<List<FieldSummary>> listAll() async {
    return const [
      FieldSummary(id: 'a', name: 'Talhão A', farmId: 'f1'),
      FieldSummary(id: 'b', name: 'Talhão B', farmId: 'f1'),
    ];
  }

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];
}

class _FakeFarms implements IFarmLookup {
  _FakeFarms({this.empty = false});

  final bool empty;

  @override
  Future<FarmSummary?> findById(String farmId) async => null;

  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async {
    if (empty) return const [];
    return const [FarmSummary(id: 'f1', clientId: 'c1', name: 'Fazenda Norte')];
  }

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

class _FakeVisits implements IVisitSessionLookup {
  _FakeVisits(this.now);

  final DateTime now;

  @override
  Future<VisitSessionSummary?> findById(String sessionId) async => null;

  @override
  Future<VisitSessionSummary?> getActiveSession() async => null;

  @override
  Future<List<VisitSessionSummary>> listFinished() async {
    return [
      VisitSessionSummary(
        id: 'v1',
        producerId: 'c1',
        status: 'finished',
        startTime: now.subtract(const Duration(days: 1)),
        areaId: 'a',
        activityType: 'visitaTecnica',
      ),
    ];
  }
}
