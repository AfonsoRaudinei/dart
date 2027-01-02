import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:soloforte_app/core/ui/sheets/soloforte_sheet.dart';

import '../../domain/occurrence.dart';
import 'occurrence_list_sheet.dart';

/// Escolha entre ocorrências feitas no mesmo ponto do mapa.
///
/// Pins de grupos diferentes ficam um sobre o outro; o de cima esconde os
/// demais. Esta lista deixa abrir qualquer um.
class OccurrenceSamePointSheet extends StatelessWidget {
  const OccurrenceSamePointSheet({
    super.key,
    required this.occurrences,
    required this.onSelected,
  });

  final List<Occurrence> occurrences;
  final void Function(Occurrence occurrence) onSelected;

  static Future<void> show(
    BuildContext context, {
    required List<Occurrence> occurrences,
    required void Function(Occurrence occurrence) onSelected,
  }) {
    return showSoloForteSheet<void>(
      context: context,
      builder: (_) => OccurrenceSamePointSheet(
        occurrences: occurrences,
        onSelected: onSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottom + 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
          child: Text(
            '${occurrences.length} ocorrências neste ponto',
            style: TextStyle(
              color: v.titleColor,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            'Escolha qual abrir.',
            style: TextStyle(color: v.subtitleColor, fontSize: 13),
          ),
        ),
        for (final occurrence in occurrences)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OccurrenceHistoryListTile(
              key: ValueKey('same_point_${occurrence.id}'),
              occurrence: occurrence,
              showCategoryIcon: false,
              onTap: () {
                Navigator.of(context).pop();
                onSelected(occurrence);
              },
            ),
          ),
      ],
    );
  }
}
