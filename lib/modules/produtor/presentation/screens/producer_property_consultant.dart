part of 'producer_property_screen.dart';

class _ConsultantDataSection extends StatelessWidget {
  const _ConsultantDataSection({
    required this.linkedClients,
    required this.tokenController,
    required this.isSubmittingToken,
    required this.onSubmitToken,
  });

  final List<ProducerLinkedClient> linkedClients;
  final TextEditingController tokenController;
  final bool isSubmittingToken;
  final VoidCallback onSubmitToken;

  @override
  Widget build(BuildContext context) {
    final tokenPanel = _TokenPanel(
      controller: tokenController,
      isSubmitting: isSubmittingToken,
      onSubmit: onSubmitToken,
    );
    final consultantData = [
      const _SectionTitle('Dados do consultor'),
      if (linkedClients.isEmpty)
        const _EmptyLinkedState()
      else
        _LinkedClientsList(clients: linkedClients),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: linkedClients.isEmpty
          ? [tokenPanel, const SizedBox(height: 20), ...consultantData]
          : [...consultantData, const SizedBox(height: 6), tokenPanel],
    );
  }
}

class _TokenPanel extends StatelessWidget {
  const _TokenPanel({
    required this.controller,
    required this.isSubmitting,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool isSubmitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const PremiumIconSquare(icon: Icons.link),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Vincular propriedade',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: context.premiumTextPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const _Caption(
            'Digite o código que seu consultor enviou para ver fazendas, talhões, relatórios e o contorno das áreas no mapa.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\-\s]')),
            ],
            decoration: const InputDecoration(
              labelText: 'Código do convite',
              hintText: 'SF-0000-0000-0000',
              prefixIcon: Icon(Icons.key_outlined),
            ),
            onSubmitted: (_) => onSubmit(),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isSubmitting ? null : onSubmit,
              icon: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
              label: const Text('Vincular'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkedClientsList extends StatelessWidget {
  const _LinkedClientsList({required this.clients});

  final List<ProducerLinkedClient> clients;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: clients.map((client) => _ClientCard(client: client)).toList(),
    );
  }
}

class _ClientCard extends ConsumerWidget {
  const _ClientCard({required this.client});

  final ProducerLinkedClient client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = [
      client.city,
      client.state,
    ].where((value) => value?.trim().isNotEmpty == true).join(' - ');
    final hasNoReports =
        client.reports.isEmpty &&
        !(client.link.share.reports && client.occurrences.isNotEmpty);
    final reportTiles = hasNoReports
        ? const <Widget>[]
        : _linkedReportTiles(client);

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: PremiumCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const PremiumIconSquare(icon: Icons.assignment_ind_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // O nome é o do cadastro, que pode ser o do produtor.
                      const _Caption('Cadastro compartilhado com você'),
                      Text(
                        client.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: context.premiumTextPrimary,
                        ),
                      ),
                      if (location.isNotEmpty) _Caption(location),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  final leave = await confirmLeaveSharedClient(context);
                  if (!leave || !context.mounted) return;
                  final message = await leaveSharedClient(ref, client);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        message ?? 'Este cliente saiu da sua lista.',
                      ),
                    ),
                  );
                },
                child: const Text('Sair da lista'),
              ),
            ),
            _CollapsibleSection(
              icon: Icons.place_outlined,
              title: 'Ocorrências',
              count: client.occurrences.length,
              emptyMessage: 'Nenhuma ocorrência liberada.',
              children: client.occurrences
                  .map((occurrence) => _OccurrenceTile(occurrence: occurrence))
                  .toList(growable: false),
            ),
            _CollapsibleSection(
              icon: Icons.description_outlined,
              title: 'Relatórios',
              count: reportTiles.length,
              emptyMessage: 'Nenhum relatório liberado.',
              children: reportTiles,
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsibleSection extends StatelessWidget {
  const _CollapsibleSection({
    required this.icon,
    required this.title,
    required this.count,
    required this.emptyMessage,
    required this.children,
  });

  final IconData icon;
  final String title;
  final int count;
  final String emptyMessage;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: PremiumTokens.hairlineThickness,
          color: context.premiumHairline,
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: Icon(icon, size: 20, color: context.themeAccent),
          title: _SectionTitle('$title ($count)'),
          children: children.isEmpty ? [_MutedText(emptyMessage)] : children,
        ),
      ],
    );
  }
}

class _OccurrenceTile extends StatelessWidget {
  const _OccurrenceTile({required this.occurrence});

  final ProducerLinkedOccurrence occurrence;

  @override
  Widget build(BuildContext context) {
    final day = occurrence.createdAt.day.toString().padLeft(2, '0');
    final month = occurrence.createdAt.month.toString().padLeft(2, '0');
    final when = '$day/$month/${occurrence.createdAt.year}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.place_outlined),
      title: Text(occurrence.title),
      subtitle: Text(when),
      trailing: occurrence.hasLocation
          ? const Icon(Icons.center_focus_strong_rounded, size: 18)
          : null,
      dense: true,
      onTap: occurrence.hasLocation
          ? () {
              context.go(
                '${AppRoutes.map}?modo=foco'
                '&lat=${occurrence.latitude!.toStringAsFixed(6)}'
                '&lng=${occurrence.longitude!.toStringAsFixed(6)}',
              );
            }
          : null,
    );
  }
}

class _EmptyLinkedState extends StatelessWidget {
  const _EmptyLinkedState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 8),
      child: PremiumEmptyCard(
        icon: Icons.link_off_outlined,
        title: 'Nenhuma propriedade vinculada',
        message:
            'Você pode usar o app sem o código, mas só verá dados do consultor depois de vincular uma propriedade.',
      ),
    );
  }
}
