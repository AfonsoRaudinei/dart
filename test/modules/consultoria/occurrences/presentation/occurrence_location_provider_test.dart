import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup_provider.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/providers/occurrence_location_provider.dart';

void main() {
  Future<String?> fieldAt(String? clientId) async {
    final container = ProviderContainer(
      overrides: [
        iFieldLookupProvider.overrideWithValue(_Fields()),
        iFarmLookupProvider.overrideWithValue(_Farms()),
      ],
    );
    addTearDown(container.dispose);
    final query = (
      fieldId: null,
      fazendaId: null,
      talhaoNome: null,
      clientId: clientId,
      lat: 0.5,
      lng: 0.5,
    );
    container.listen(occurrenceLocationProvider(query), (_, _) {});
    final label = await container.read(
      occurrenceLocationProvider(query).future,
    );
    return label?.fieldId;
  }

  test('só o desenho do cliente, o menor deles', () async {
    expect(await fieldAt('c1'), 'pivo-c1');
    expect(await fieldAt('c2'), 'menor-c2');
  });

  test('sem desenho do cliente, nunca o do vizinho', () async {
    expect(await fieldAt('c3'), 'sem-dono');
  });

  test(
    'sem cliente, ponto disputado por dois donos não escolhe um deles',
    () async {
      expect(await fieldAt(null), isNull);
    },
  );

  test('fazenda inexistente e talhão sem cliente não vincula o ponto', () async {
    final container = ProviderContainer(
      overrides: [
        iFieldLookupProvider.overrideWithValue(_OrphanFarmFields()),
        iFarmLookupProvider.overrideWithValue(_Farms()),
      ],
    );
    addTearDown(container.dispose);
    const query = (
      fieldId: 'orfao',
      fazendaId: 'farm-missing',
      talhaoNome: 'Talhão órfão',
      clientId: null,
      lat: 0.5,
      lng: 0.5,
    );
    container.listen(occurrenceLocationProvider(query), (_, _) {});
    final label = await container.read(occurrenceLocationProvider(query).future);
    expect(label, isNull);
  });
}

FieldSummary _square(String id, String? clientId, double areaHa) =>
    FieldSummary(
      id: id,
      name: id,
      farmId: '',
      clientId: clientId,
      areaHa: areaHa,
      geometry:
          '{"type":"Polygon","coordinates":[[[0,0],[1,0],[1,1],[0,1],[0,0]]]}',
    );

class _Fields implements IFieldLookup {
  @override
  Future<List<FieldSummary>> listAll() async => [
    _square('menor-c2', 'c2', 5),
    _square('gleba-c1', 'c1', 100),
    _square('pivo-c1', 'c1', 25),
    _square('sem-dono', null, 1),
  ];

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];

  @override
  Future<FieldSummary?> findById(String fieldId) async => null;
}

class _OrphanFarmFields implements IFieldLookup {
  @override
  Future<List<FieldSummary>> listAll() async => [
    const FieldSummary(
      id: 'orfao',
      name: 'Talhão órfão',
      farmId: 'farm-missing',
      clientId: null,
      areaHa: 10,
      geometry:
          '{"type":"Polygon","coordinates":[[[0,0],[1,0],[1,1],[0,1],[0,0]]]}',
    ),
  ];

  @override
  Future<List<FieldSummary>> listByFarmId(String farmId) async => const [];

  @override
  Future<FieldSummary?> findById(String fieldId) async =>
      fieldId == 'orfao' ? (await listAll()).first : null;
}

class _Farms implements IFarmLookup {
  @override
  Future<List<FarmSummary>> getFarmsByClient(String clientId) async => const [];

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
