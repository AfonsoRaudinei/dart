import 'package:soloforte_app/core/contracts/i_visit_client_lookup.dart';
import 'package:soloforte_app/core/contracts/visit_client_hierarchy.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';

/// Junta o cadastro próprio com o cliente que outro consultor compartilhou.
///
/// O vínculo não entra na tabela `clients` (ADR-071). A busca de Iniciar
/// Visita lia só essa tabela, então o produtor da lista Clientes sumia.
/// Id que já é da conta fica com o cadastro próprio.
class SharedVisitClientLookup implements IVisitClientLookup {
  SharedVisitClientLookup({
    required IVisitClientLookup owned,
    required Future<List<ProducerLinkedClient>> Function() loadShared,
  }) : _owned = owned,
       _loadShared = loadShared;

  final IVisitClientLookup _owned;
  final Future<List<ProducerLinkedClient>> Function() _loadShared;

  @override
  Future<List<VisitClientSummary>> listActiveClients() async {
    final owned = await _owned.listActiveClients();
    return mergeOwnedAndSharedVisitClients(
      owned: owned,
      shared: await _shared(),
    );
  }

  @override
  Future<List<VisitFarmSummary>> listFarmsByClient(String clientId) async {
    final ownedClients = await _owned.listActiveClients();
    if (ownedClients.any((client) => client.id == clientId)) {
      return _owned.listFarmsByClient(clientId);
    }
    final shared = await _sharedClient(clientId);
    if (shared == null || !_shareOpensFarms(shared)) return const [];
    return [
      for (final farm in shared.farms)
        if (farm.id.trim().isNotEmpty)
          VisitFarmSummary(id: farm.id, name: _label(farm.name, 'Fazenda')),
    ];
  }

  @override
  Future<List<VisitFieldSummary>> listFieldsByFarm(String farmId) async {
    final owned = await _owned.listFieldsByFarm(farmId);
    if (owned.isNotEmpty) return owned;
    final match = await _sharedFarm(farmId);
    if (match == null || !match.client.link.share.fields) return owned;
    return [
      for (final field in match.farm.fields)
        if (field.id.trim().isNotEmpty)
          VisitFieldSummary(id: field.id, name: _label(field.name, 'Talhão')),
    ];
  }

  @override
  Future<VisitClientHierarchy?> getClientHierarchy(String clientId) async {
    final owned = await _owned.getClientHierarchy(clientId);
    if (owned != null) return owned;
    final shared = await _sharedClient(clientId);
    if (shared == null) return null;
    final showFarms = _shareOpensFarms(shared);
    final showFields = shared.link.share.fields;
    return VisitClientHierarchy(
      id: shared.link.clientId,
      name: _label(shared.name, 'Produtor'),
      farms: [
        if (showFarms)
          for (final farm in shared.farms)
            if (farm.id.trim().isNotEmpty)
              VisitFarmDetailSummary(
                id: farm.id,
                name: _label(farm.name, 'Fazenda'),
                fields: [
                  if (showFields)
                    for (final field in farm.fields)
                      if (field.id.trim().isNotEmpty)
                        VisitFieldDetailSummary(
                          id: field.id,
                          name: _label(field.name, 'Talhão'),
                          areaHa: field.areaHa,
                        ),
                ],
              ),
      ],
    );
  }

  /// Falha de rede no vínculo não esconde os produtores da própria conta.
  Future<List<ProducerLinkedClient>> _shared() async {
    try {
      return await _loadShared();
    } catch (_) {
      return const [];
    }
  }

  Future<ProducerLinkedClient?> _sharedClient(String clientId) async {
    final id = clientId.trim();
    if (id.isEmpty) return null;
    for (final client in await _shared()) {
      if (client.link.clientId == id) return client;
    }
    return null;
  }

  Future<({ProducerLinkedClient client, ProducerLinkedFarm farm})?> _sharedFarm(
    String farmId,
  ) async {
    final id = farmId.trim();
    if (id.isEmpty) return null;
    for (final client in await _shared()) {
      if (!_shareOpensFarms(client)) continue;
      for (final farm in client.farms) {
        if (farm.id == id) return (client: client, farm: farm);
      }
    }
    return null;
  }

  static bool _shareOpensFarms(ProducerLinkedClient client) =>
      client.link.share.farms || client.link.share.fields;

  static String _label(String raw, String fallback) {
    final name = raw.trim();
    return name.isEmpty ? fallback : name;
  }
}

/// O mapa já pode ter o vínculo em memória. Lista vazia em cache continua
/// vazia: não troca o nome real por uma leitura local sem o cadastro.
Future<List<ProducerLinkedClient>> loadSharedVisitClientsForLookup({
  required List<ProducerLinkedClient>? cached,
  required Future<List<ProducerLinkedClient>> Function() loadRemote,
}) async {
  if (cached != null) return cached;
  return loadRemote();
}

/// Cadastro próprio primeiro. O mesmo id no vínculo não entra de novo.
List<VisitClientSummary> mergeOwnedAndSharedVisitClients({
  required List<VisitClientSummary> owned,
  required List<ProducerLinkedClient> shared,
}) {
  final seen = owned.map((client) => client.id).toSet();
  final extra = <VisitClientSummary>[];
  for (final client in shared) {
    final id = client.link.clientId.trim();
    final name = client.name.trim();
    if (id.isEmpty || name.isEmpty || !seen.add(id)) continue;
    extra.add(VisitClientSummary(id: id, name: name));
  }
  return [...owned, ...extra];
}
