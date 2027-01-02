import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/state/hidden_occurrences_state.dart';
import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_group.dart';

/// Linha da ficha: tira a ocorrência do mapa (com desfazer) ou a devolve.
class OccurrenceHideFromMapButton extends ConsumerWidget {
  const OccurrenceHideFromMapButton({super.key, required this.occurrenceId});

  final String occurrenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref
        .watch(hiddenOccurrencesProvider)
        .contains(occurrenceSourceId(occurrenceId));

    return SheetActionRow(
      key: const Key('occurrence_hide_from_map_btn'),
      icon: hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
      label: hidden ? 'Mostrar no mapa' : 'Ocultar do mapa',
      onTap: () => toggleOccurrenceHiddenFromMap(
        context,
        ref,
        occurrenceId,
        hidden: hidden,
      ),
    );
  }
}

/// Tira a ocorrência do mapa (com desfazer) ou a devolve.
void toggleOccurrenceHiddenFromMap(
  BuildContext context,
  WidgetRef ref,
  String occurrenceId, {
  required bool hidden,
}) {
  HapticFeedback.selectionClick();
  final notifier = ref.read(hiddenOccurrencesProvider.notifier);
  if (hidden) {
    notifier.show(occurrenceId);
    return;
  }
  // A ficha fecha: o "Desfazer" não pode depender do ref dela.
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.maybeOf(context);
  notifier.hide(occurrenceId);
  Navigator.of(context).pop();
  messenger?.showSnackBar(
    SnackBar(
      content: const Text('Ocorrência oculta do mapa.'),
      duration: const Duration(seconds: 4),
      persist: false,
      action: SnackBarAction(
        label: 'Desfazer',
        onPressed: () => container
            .read(hiddenOccurrencesProvider.notifier)
            .show(occurrenceId),
      ),
    ),
  );
}
