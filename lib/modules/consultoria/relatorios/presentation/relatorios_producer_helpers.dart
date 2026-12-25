part of 'relatorios_page.dart';

/// Busca de produtor — visível sempre que há produtor; a escolha só é
/// obrigatória quando há mais de um clientId.
class _RelatoriosProducerSelector extends ConsumerWidget {
  final List<String> producerIds;
  final Map<String, int> itemCounts;
  final String? selectedClientId;
  final ValueChanged<String> onSelected;

  const _RelatoriosProducerSelector({
    required this.producerIds,
    required this.itemCounts,
    required this.selectedClientId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labelsAsync = ref.watch(
      _relatoriosProducerLabelsProvider(producerIds.join('|')),
    );

    return labelsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (_, __) =>
          _producerSearch(context, {for (final id in producerIds) id: id}),
      data: (labels) => _producerSearch(context, labels),
    );
  }

  Widget _producerSearch(BuildContext context, Map<String, String> labels) {
    final options = [
      for (final id in producerIds)
        ClientSummary(
          id: id,
          name: '${labels[id] ?? id} · ${_registrosLabel(itemCounts[id] ?? 0)}',
          active: true,
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Material(
      type: MaterialType.transparency,
      child: SheetClientSearchField(
        clients: options,
        selectedClientId: selectedClientId,
        hintText: 'Buscar produtor',
        // Apagar o texto não desfaz a escolha: a lista só muda ao tocar outro.
        onChanged: (client) {
          if (client != null) onSelected(client.id);
        },
      ),
    );
  }
}

final _relatoriosProducerLabelsProvider = FutureProvider.autoDispose
    .family<Map<String, String>, String>((ref, producerKey) async {
      if (producerKey.isEmpty) return const {};
      final producerIds = producerKey.split('|');
      final lookup = ref.read(clientLookupProvider);
      final labels = <String, String>{};
      for (final id in producerIds) {
        labels[id] = await _resolveClienteNome(lookup, id);
      }
      return labels;
    });

Future<String> _resolveClienteNome(
  IClientLookup lookup,
  String clientId,
) async {
  try {
    final client = await lookup.findById(clientId);
    final name = client?.name.trim();
    if (name != null && name.isNotEmpty) return name;
  } catch (_) {
    // Lookup indisponível em testes sem override.
  }
  return clientId;
}

Future<String> _resolveClienteNomeForId(WidgetRef ref, String clientId) {
  return _resolveClienteNome(ref.read(clientLookupProvider), clientId);
}

List<RelatorioTecnico> _sortRelatoriosByPeriodStart(
  List<RelatorioTecnico> relatorios,
) {
  final sorted = [...relatorios]
    ..sort((a, b) => b.periodStart.compareTo(a.periodStart));
  return sorted;
}

List<Occurrence> _sortOccurrencesByCreatedAt(
  List<Occurrence> occurrences, {
  bool oldestFirst = false,
}) {
  final sorted = [...occurrences]
    ..sort(
      (a, b) => oldestFirst
          ? a.createdAt.compareTo(b.createdAt)
          : b.createdAt.compareTo(a.createdAt),
    );
  return sorted;
}

/// Vínculo autorizado decide se o conjunto está pronto. Propriedade própria
/// só entra quando já resolveu; refresh com valor anterior não zera a lista.
({bool ready, Set<String> ids}) resolveProducerAllowedClients({
  required bool authorizedHasValue,
  required bool authorizedHasError,
  required Set<String> authorizedIds,
  required bool ownHasValue,
  required bool ownHasError,
  required String? ownClientId,
}) {
  if (!authorizedHasValue || authorizedHasError) {
    return (ready: false, ids: <String>{});
  }

  final ids = <String>{
    for (final raw in authorizedIds)
      if (raw.trim().isNotEmpty) raw.trim(),
  };
  if (ownHasValue && !ownHasError) {
    final ownId = ownClientId?.trim() ?? '';
    if (ownId.isNotEmpty) ids.add(ownId);
  }
  return (ready: true, ids: ids);
}

/// Produtor só vê clientId do vínculo ativo ou da propriedade própria.
/// Enquanto o conjunto não está pronto, a lista fica vazia.
List<T> scopeRowsToAllowedClients<T>({
  required bool isProdutor,
  required bool allowedReady,
  required Set<String> allowedClientIds,
  required List<T> rows,
  required String? Function(T row) clientIdOf,
}) {
  if (!isProdutor) return rows;
  if (!allowedReady) return List<T>.empty();
  return rows.where((row) {
    final id = clientIdOf(row)?.trim() ?? '';
    return id.isNotEmpty && allowedClientIds.contains(id);
  }).toList();
}

Map<String, int> _producerCountsFromIds(Iterable<String?> clientIds) {
  final counts = <String, int>{};
  for (final raw in clientIds) {
    final id = raw?.trim();
    if (id == null || id.isEmpty) continue;
    counts[id] = (counts[id] ?? 0) + 1;
  }
  return counts;
}

/// Produtor efetivo na aba Relatórios: escolha explícita, rota `clienteId` ou único.
String? resolveRelatoriosProducerClientId({
  required String? selectedClientId,
  required String? routeClientId,
  required List<String> producerIds,
}) {
  if (selectedClientId != null && producerIds.contains(selectedClientId)) {
    return selectedClientId;
  }
  final route = routeClientId?.trim();
  if (route != null && route.isNotEmpty && producerIds.contains(route)) {
    return route;
  }
  if (producerIds.length == 1) return producerIds.first;
  return null;
}

Widget _relatoriosProducerSelectorBlock({
  required BuildContext context,
  required List<String> producerIds,
  required Map<String, int> itemCounts,
  required String? effectiveClientId,
  required ValueChanged<String> onSelected,
  String label = 'Produtor',
}) {
  if (producerIds.isEmpty) return const SizedBox.shrink();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.premiumTextSecondary,
          ),
        ),
      ),
      _RelatoriosProducerSelector(
        producerIds: producerIds,
        itemCounts: itemCounts,
        selectedClientId: effectiveClientId,
        onSelected: onSelected,
      ),
      const SizedBox(height: 12),
    ],
  );
}

/// "1 registro" / "40 registros": o número ao lado do produtor diz o que conta.
String _registrosLabel(int count) =>
    count == 1 ? '1 registro' : '$count registros';
