import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/app/shared_visit_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/core/contracts/i_visit_client_lookup.dart';
import 'package:soloforte_app/core/contracts/visit_client_hierarchy.dart';
import 'package:soloforte_app/modules/map/presentation/widgets/visit_sheet_inline_picker.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';

void main() {
  final owned = _OwnedLookup();
  late List<ProducerLinkedClient> shared;
  late SharedVisitClientLookup lookup;

  setUp(() {
    shared = [_jonathan()];
    lookup = SharedVisitClientLookup(
      owned: owned,
      loadShared: () async => shared,
    );
  });

  test(
    'jo encontra o produtor compartilhado e não duplica o cadastro próprio',
    () async {
      final clients = await lookup.listActiveClients();
      expect(clients.map((client) => client.id), ['proprio', 'jonathan']);
      expect(filterVisitClients(clients, 'jo').map((client) => client.name), [
        'JONATHAN PEREIRA DOS SANTOS',
      ]);

      shared = [
        _jonathan(),
        _jonathan(id: 'proprio', name: 'Outro nome do mesmo id'),
      ];
      final merged = await lookup.listActiveClients();
      expect(merged.where((client) => client.id == 'proprio'), hasLength(1));
      expect(
        merged.firstWhere((client) => client.id == 'proprio').name,
        'Cliente TESTE',
      );
    },
  );

  test(
    'fazenda e talhão saem do vínculo, sem substituir o cadastro próprio',
    () async {
      final farms = await lookup.listFarmsByClient('jonathan');
      expect(farms.map((farm) => '${farm.id}|${farm.name}'), [
        'farm-1|Fazenda Pium',
      ]);

      final fields = await lookup.listFieldsByFarm('farm-1');
      expect(fields.map((field) => '${field.id}|${field.name}'), [
        'field-1|Talhão Norte',
      ]);

      final ownFarms = await lookup.listFarmsByClient('proprio');
      expect(ownFarms.map((farm) => '${farm.id}|${farm.name}'), [
        'farm-own|Fazenda própria',
      ]);

      final hierarchy = await lookup.getClientHierarchy('jonathan');
      expect(hierarchy?.name, 'JONATHAN PEREIRA DOS SANTOS');
      expect(hierarchy?.farms.single.fields.single.id, 'field-1');
    },
  );

  test(
    'sem fazenda nem talhão liberados a visita ainda acha o produtor',
    () async {
      shared = [
        _jonathan(
          share: const ProducerShareSelection(farms: false, fields: false),
        ),
      ];
      expect(await lookup.listFarmsByClient('jonathan'), isEmpty);
      expect(await lookup.listFieldsByFarm('farm-1'), isEmpty);
      final hierarchy = await lookup.getClientHierarchy('jonathan');
      expect(hierarchy?.farms, isEmpty);
      expect(
        (await lookup.listActiveClients()).map((c) => c.id),
        contains('jonathan'),
      );
    },
  );

  test('cache do mapa vence a leitura vazia da rede', () async {
    lookup = SharedVisitClientLookup(
      owned: owned,
      loadShared: () => loadSharedVisitClientsForLookup(
        cached: [_jonathan()],
        loadRemote: () async => throw Exception('sem rede'),
      ),
    );
    final clients = await lookup.listActiveClients();
    expect(
      clients.map((client) => client.name),
      contains('JONATHAN PEREIRA DOS SANTOS'),
    );
    final farms = await lookup.listFarmsByClient('jonathan');
    expect(farms.single.name, 'Fazenda Pium');

    var called = false;
    final empty = await loadSharedVisitClientsForLookup(
      cached: const [],
      loadRemote: () async {
        called = true;
        return [_jonathan()];
      },
    );
    expect(called, isFalse);
    expect(empty, isEmpty);
  });

  test('falha ao ler o vínculo mantém os produtores da conta', () async {
    lookup = SharedVisitClientLookup(
      owned: owned,
      loadShared: () async => throw Exception('sem rede'),
    );
    final clients = await lookup.listActiveClients();
    expect(clients.map((client) => client.id), ['proprio']);
  });
}

class _OwnedLookup implements IVisitClientLookup {
  @override
  Future<List<VisitClientSummary>> listActiveClients() async {
    return const [VisitClientSummary(id: 'proprio', name: 'Cliente TESTE')];
  }

  @override
  Future<List<VisitFarmSummary>> listFarmsByClient(String clientId) async {
    if (clientId != 'proprio') return const [];
    return const [VisitFarmSummary(id: 'farm-own', name: 'Fazenda própria')];
  }

  @override
  Future<List<VisitFieldSummary>> listFieldsByFarm(String farmId) async {
    return const [];
  }

  @override
  Future<VisitClientHierarchy?> getClientHierarchy(String clientId) async {
    if (clientId != 'proprio') return null;
    return const VisitClientHierarchy(
      id: 'proprio',
      name: 'Cliente TESTE',
      farms: [],
    );
  }
}

ProducerLinkedClient _jonathan({
  String id = 'jonathan',
  String name = 'JONATHAN PEREIRA DOS SANTOS',
  ProducerShareSelection share = const ProducerShareSelection(),
}) {
  final now = DateTime.utc(2026, 11, 30);
  return ProducerLinkedClient(
    link: ProducerClientLink(
      id: 'link-$id',
      consultorUserId: 'dono',
      clientId: id,
      producerUserId: 'recebe',
      status: 'active',
      expiresAt: now,
      usedAt: now,
      createdAt: now,
      updatedAt: now,
      share: share,
    ),
    name: name,
    phone: '61999796480',
    email: null,
    city: 'Pium',
    state: 'TO',
    farms: [
      const ProducerLinkedFarm(
        id: 'farm-1',
        name: 'Fazenda Pium',
        city: 'Pium',
        state: 'TO',
        areaHa: 12,
        fields: [
          ProducerLinkedField(id: 'field-1', name: 'Talhão Norte', areaHa: 12),
        ],
      ),
    ],
    reports: const [],
  );
}
