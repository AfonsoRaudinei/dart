import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:soloforte_app/core/ui/sheets/soloforte_sheet.dart';

import '../../domain/client.dart';
import '../../domain/enums/cultura_tipo.dart';
import '../client_list_filter_logic.dart';
import '../client_list_filter_options.dart';
import '../providers/clients_providers.dart';

Future<void> showClientListFiltersSheet(BuildContext context) {
  return showSoloForteSheet<void>(
    context: context,
    maxHeightFraction: 0.86,
    builder: (_) => const ClientListFiltersSheet(),
  );
}

/// Filtros avançados da lista Clientes.
///
/// Só oferece o que existe nos clientes, com a quantidade de cada opção, e o
/// botão diz quantos clientes vão aparecer.
class ClientListFiltersSheet extends ConsumerStatefulWidget {
  const ClientListFiltersSheet({super.key});

  @override
  ConsumerState<ClientListFiltersSheet> createState() =>
      _ClientListFiltersSheetState();
}

class _ClientListFiltersSheetState
    extends ConsumerState<ClientListFiltersSheet> {
  late ClientListAdvancedFilters _draft = ref.read(
    clientAdvancedFiltersProvider,
  );

  void _toggleCity(String key) {
    final next = {..._draft.cityKeys};
    if (!next.remove(key)) next.add(key);
    setState(() => _draft = _draft.copyWith(cityKeys: next));
  }

  void _toggleCultura(CulturaTipo tipo) {
    final next = {..._draft.culturas};
    if (!next.remove(tipo)) next.add(tipo);
    setState(() => _draft = _draft.copyWith(culturas: next));
  }

  /// Tocar de novo na faixa marcada volta para qualquer área.
  void _toggleArea(ClientListAreaRange range) {
    setState(
      () => _draft = _draft.areaRange == range
          ? _draft.copyWith(clearAreaRange: true)
          : _draft.copyWith(areaRange: range),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    final clients =
        ref.watch(clientsListProvider).valueOrNull ?? const <Client>[];
    final culturas =
        ref.watch(clientListCulturaIndexProvider).valueOrNull ??
        const <String, List<ClientListCulturaRow>>{};
    final options = ClientListFilterOptions.of(
      clients: clients,
      culturasByClientId: culturas,
      draft: _draft,
    );
    final results = applyClientListFilters(
      clients: clients,
      statusFilter: ref.watch(clientFilterProvider),
      search: ref.watch(clientSearchProvider),
      advanced: _draft,
      culturasByClientId: culturas,
    ).length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        // kFabSafeArea não inclui a faixa inferior: o botão flutuante não
        // pode cobrir o botão de aplicar.
        math.max(
          kFabSafeArea + MediaQuery.viewPaddingOf(context).bottom + 8,
          16,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Filtrar clientes',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: visual.titleColor,
                  ),
                ),
              ),
              if (_draft.hasAny)
                TextButton(
                  onPressed: () => setState(
                    () => _draft = const ClientListAdvancedFilters(),
                  ),
                  child: const Text('Limpar'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                if (options.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Ainda não há o que filtrar. Preencha cidade, cultura '
                      'ou área no cadastro dos seus clientes.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: visual.subtitleColor,
                      ),
                    ),
                  ),
                if (options.cities.isNotEmpty)
                  _Group(
                    title: 'Cidade',
                    children: [
                      for (final option in options.cities)
                        _Option(
                          label: clientCityKeyLabel(option.value),
                          count: option.count,
                          selected: _draft.cityKeys.contains(option.value),
                          onTap: () => _toggleCity(option.value),
                        ),
                    ],
                  ),
                if (options.culturas.isNotEmpty)
                  _Group(
                    title: 'Cultura',
                    children: [
                      for (final option in options.culturas)
                        _Option(
                          label: option.value.label,
                          count: option.count,
                          selected: _draft.culturas.contains(option.value),
                          onTap: () => _toggleCultura(option.value),
                        ),
                    ],
                  ),
                if (options.areas.isNotEmpty)
                  _Group(
                    title: 'Área',
                    children: [
                      for (final option in options.areas)
                        _Option(
                          label: option.value.label,
                          count: option.count,
                          selected: _draft.areaRange == option.value,
                          onTap: () => _toggleArea(option.value),
                        ),
                    ],
                  ),
                Text(
                  'Clientes compartilhados com você não entram nestes filtros.',
                  style: TextStyle(fontSize: 12, color: visual.subtitleColor),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              backgroundColor: visual.ctaBackground,
              foregroundColor: visual.ctaText,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(visual.ctaRadius),
              ),
            ),
            // Sem filtro ligado, o botão continua valendo para limpar.
            onPressed: _draft.hasAny && results == 0
                ? null
                : () {
                    ref.read(clientAdvancedFiltersProvider.notifier).state =
                        _draft;
                    Navigator.of(context).pop();
                  },
            child: Text(clientListFilterResultLabel(results)),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: visual.cardBackground,
        borderRadius: BorderRadius.circular(visual.cardRadius),
        border: Border.all(color: visual.cardBorder),
        boxShadow: visual.cardShadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: visual.titleColor,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return ChoiceChip(
      label: Text('$label · $count'),
      selected: selected,
      showCheckmark: false,
      avatar: selected
          ? Icon(Icons.check, size: 16, color: visual.titleColor)
          : null,
      labelStyle: TextStyle(
        fontSize: 13,
        color: visual.titleColor,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      backgroundColor: visual.inputFill,
      selectedColor: visual.chipBorderActive.withValues(alpha: 0.16),
      side: BorderSide(
        color: selected ? visual.chipBorderActive : visual.chipBorderInactive,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(visual.chipRadius),
      ),
      onSelected: (_) => onTap(),
    );
  }
}
