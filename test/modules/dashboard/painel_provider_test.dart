import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_read_provider.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_latest_lookup.dart';
import 'package:soloforte_app/core/contracts/i_ndvi_latest_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/ndvi_latest_summary.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/dashboard/analytics/painel_providers.dart';

void main() {
  test(
    'painelSnapshotProvider agrega com os cinco contratos sobrescritos',
    () async {
      final anchor = DateTime.now();
      final container = ProviderContainer(overrides: _painelOverrides(anchor));
      addTearDown(container.dispose);

      final snapshot = await container.read(painelSnapshotProvider('c1').future);

      expect(snapshot.pests.single.total, 1);
      expect(snapshot.comDano.single.name, 'Talhão A');
      expect(snapshot.semVisita.single.name, 'Talhão B');
      expect(snapshot.hasError, isFalse);
    },
  );

  test('painelSnapshotProvider propaga falha de clientes', () async {
    final anchor = DateTime.now();
    final container = ProviderContainer(
      overrides: [
        clientLookupProvider.overrideWithValue(_FakeClients(throwOnRead: true)),
        occurrenceReadProvider.overrideWithValue(_FakeOccurrences(anchor)),
        iFieldLookupProvider.overrideWithValue(_FakeFields()),
        iFarmLookupProvider.overrideWithValue(_FakeFarms()),
        visitSessionLookupProvider.overrideWithValue(_FakeVisits(anchor)),
        ndviLatestLookupProvider.overrideWithValue(_FakeNdvi()),
      ],
    );
    addTearDown(container.dispose);

    final snapshot = await container.read(painelSnapshotProvider(null).future);

    expect(snapshot.occurrenceError, isNotNull);
    expect(snapshot.pests, isEmpty);
    expect(snapshot.visits, isNotEmpty);
  });
}

List<Override> _painelOverrides(DateTime anchor) {
  return [
    clientLookupProvider.overrideWithValue(_FakeClients()),
    occurrenceReadProvider.overrideWithValue(_FakeOccurrences(anchor)),
    iFieldLookupProvider.overrideWithValue(_FakeFields()),
    iFarmLookupProvider.overrideWithValue(_FakeFarms()),
    visitSessionLookupProvider.overrideWithValue(_FakeVisits(anchor)),
    ndviLatestLookupProvider.overrideWithValue(_FakeNdvi()),
  ];
}

class _FakeNdvi implements INdviLatestLookup {
  @override
  Future<NdviLatestSummary?> getLatest(
    String fieldId, {
    String? imageDate,
    DateTime? onOrBefore,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    return null;
  }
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
  _FakeOccurrences(this.anchor);

  final DateTime anchor;

  @override
  Future<List<OccurrenceSummary>> getAuthorizedBySessionId(
    String sessionId,
    Set<String> authorizedClientIds,
  ) async {
    return const [];
  }

  @override
  Future<List<OccurrenceSummary>> getByClientId(String clientId) async {
    return [
      OccurrenceSummary(
        id: 'o1',
        type: 'doenca',
        description: '',
        registradaEm: anchor.subtract(const Duration(days: 3)),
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
  @override
  Future<FarmSummary?> findById(String farmId) async => null;

  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async {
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
  _FakeVisits(this.anchor);

  final DateTime anchor;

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
        startTime: anchor.subtract(const Duration(days: 1)),
        areaId: 'a',
        activityType: 'visitaTecnica',
      ),
    ];
  }
}
