import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../modules/consultoria/clients/presentation/providers/clients_providers.dart';
import '../../../modules/produtor/data/producer_link_models.dart';
import '../../screens/map/layers/linked_consultant_field_layer.dart';
import '../../theme/premium/design_tokens.dart';
import '../premium/premium_card.dart';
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
      final search = ref.watch(clientSearchProvider).trim().toLowerCase();
      if (search.isEmpty) return clients;
      return [
        for (final client in clients)
          if (client.name.toLowerCase().contains(search)) client,
      ];
    });

/// Cartões dos clientes compartilhados, dentro da lista Clientes.
class SharedClientsSection extends ConsumerWidget {
  const SharedClientsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clients = ref.watch(visibleSharedClientsProvider);
    if (clients.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        children: [
          for (final client in clients)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SharedClientCard(
                key: ValueKey('shared-${client.link.clientId}'),
                client: client,
              ),
            ),
        ],
      ),
    );
  }
}

class SharedClientCard extends StatelessWidget {
  const SharedClientCard({super.key, required this.client});

  final ProducerLinkedClient client;

  @override
  Widget build(BuildContext context) {
    final location = sharedClientLocation(client);
    final phone = client.phone?.trim() ?? '';
    final initial = client.name.trim().isEmpty
        ? '?'
        : client.name.trim().substring(0, 1).toUpperCase();

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showSoloForteSheet<void>(
          context: context,
          maxHeightFraction: 0.92,
          builder: (_) =>
              SharedClientDetailSheet(client: client, hostContext: context),
        ),
        child: PremiumCard(
          child: Row(
            children: [
              PremiumIconSquare(text: initial, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      client.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.premiumTextPrimary,
                      ),
                    ),
                    for (final line in [location, phone])
                      if (line.isNotEmpty)
                        Text(
                          line,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.premiumTextSecondary,
                          ),
                        ),
                    const SizedBox(height: 6),
                    SharedClientBadge(sharedBy: client.sharedBy),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: context.premiumTextTertiary),
            ],
          ),
        ),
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
