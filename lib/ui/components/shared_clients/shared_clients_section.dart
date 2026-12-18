import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_shared_consultant_cadastro_writer_provider.dart';
import '../../../core/ui/sheets/soloforte_sheet.dart';
import 'leave_shared_client.dart';
import '../../../modules/consultoria/clients/presentation/providers/clients_providers.dart';
import '../../../modules/consultoria/clients/presentation/widgets/client_list_card.dart';
import '../../../modules/produtor/data/producer_link_models.dart';
import '../../screens/map/layers/linked_consultant_field_layer.dart';
import '../../theme/premium/design_tokens.dart';
import 'shared_client_detail_sheet.dart';

/// Clientes que outro consultor compartilhou, filtrados pela busca da lista.
///
/// Ficam fora em "Inativos" e com filtros avançados: esses dados não vêm no
/// vínculo, e mostrar o cliente daria um resultado enganoso. ADR-071.
final visibleSharedClientsProvider =
    Provider.autoDispose<List<ProducerLinkedClient>>((ref) {
      final clients =
          ref.watch(linkedConsultantMapClientsProvider).valueOrNull ??
          const <ProducerLinkedClient>[];
      if (ref.watch(clientFilterProvider) == 'Inativos' ||
          ref.watch(clientAdvancedFiltersProvider).hasAny) {
        return const [];
      }
      final materialized =
          ref.watch(materializedSharedSourceIdsProvider).valueOrNull ??
          const <String>{};
      final visible = [
        for (final client in clients)
          if (!materialized.contains(client.link.clientId)) client,
      ];
      final search = ref.watch(clientSearchProvider).trim().toLowerCase();
      if (search.isEmpty) return visible;
      return [
        for (final client in visible)
          if (client.name.toLowerCase().contains(search)) client,
      ];
    });

/// Origens já copiadas para a conta do consultor. Some da seção compartilhada.
final materializedSharedSourceIdsProvider = FutureProvider<Set<String>>((
  ref,
) async {
  try {
    return ref
        .watch(sharedConsultantCadastroWriterProvider)
        .materializedSourceClientIds();
  } catch (_) {
    return {};
  }
});

/// Cartões dos clientes compartilhados, dentro da lista Clientes.
class SharedClientsSection extends ConsumerStatefulWidget {
  const SharedClientsSection({super.key});

  @override
  ConsumerState<SharedClientsSection> createState() =>
      _SharedClientsSectionState();
}

class _SharedClientsSectionState extends ConsumerState<SharedClientsSection> {
  /// Some o cartão na hora; o provider pode ainda devolver o cliente no reload.
  final _dismissedClientIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final clients = ref
        .watch(visibleSharedClientsProvider)
        .where((c) => !_dismissedClientIds.contains(c.link.clientId))
        .toList(growable: false);
    if (clients.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          for (final (index, client) in clients.indexed)
            Padding(
              // O último não soma espaço: a lista própria já começa afastada.
              padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
              child: Dismissible(
                key: ValueKey('shared-${client.link.clientId}'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF3B30),
                    borderRadius: BorderRadius.circular(
                      PremiumTokens.borderRadiusMd,
                    ),
                  ),
                  child: const Icon(
                    Icons.logout,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                confirmDismiss: (_) => _leaveShared(context, client),
                child: SharedClientCard(client: client),
              ),
            ),
        ],
      ),
    );
  }

  Future<bool> _leaveShared(
    BuildContext context,
    ProducerLinkedClient client,
  ) async {
    final leave = await confirmLeaveSharedClient(context);
    if (!leave) return false;
    final message = await leaveSharedClient(ref, client);
    if (!context.mounted) return message == null;
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return false;
    }
    setState(() {
      _dismissedClientIds.add(client.link.clientId);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${client.name} saiu da sua lista.')),
    );
    return true;
  }
}

class SharedClientCard extends StatelessWidget {
  const SharedClientCard({super.key, required this.client});

  final ProducerLinkedClient client;

  @override
  Widget build(BuildContext context) {
    return ClientListCard(
      name: client.name,
      details: [sharedClientLocation(client), client.phone ?? ''],
      badge: SharedClientBadge(sharedBy: client.sharedBy),
      onTap: () => showSoloForteSheet<void>(
        context: context,
        maxHeightFraction: 0.92,
        builder: (_) =>
            SharedClientDetailSheet(client: client, hostContext: context),
      ),
    );
  }
}

/// Fundo claro com texto escuro: legível no tema claro e no escuro.
class SharedClientBadge extends StatelessWidget {
  const SharedClientBadge({super.key, this.sharedBy});

  final String? sharedBy;

  @override
  Widget build(BuildContext context) {
    final owner = sharedBy?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE0ECFF),
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
      ),
      child: Text(
        owner.isEmpty ? 'Compartilhado' : 'Compartilhado por $owner',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1F2937),
        ),
      ),
    );
  }
}

String sharedClientLocation(ProducerLinkedClient client) => [
  client.city,
  client.state,
].where((value) => value?.trim().isNotEmpty == true).join(' - ');
