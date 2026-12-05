part of 'relatorios_page.dart';

/// Olho do cartão: mostra ou tira a ocorrência do mapa sem abrir o relatório.
class _OccurrenceMapEyeButton extends ConsumerWidget {
  const _OccurrenceMapEyeButton({required this.occurrenceId});

  final String occurrenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref
        .watch(hiddenOccurrencesProvider)
        .contains(occurrenceSourceId(occurrenceId));
    return IconButton(
      key: Key('occurrence_map_eye_$occurrenceId'),
      tooltip: hidden ? 'Mostrar no mapa' : 'Ocultar do mapa',
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 20,
        color: hidden ? context.premiumTextSecondary : context.themeAccent,
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        final notifier = ref.read(hiddenOccurrencesProvider.notifier);
        hidden ? notifier.show(occurrenceId) : notifier.hide(occurrenceId);
      },
    );
  }
}

/// Só aparece quando há ocorrência oculta, para ninguém achar que sumiu.
class _HiddenOccurrencesBar extends StatelessWidget {
  const _HiddenOccurrencesBar({
    required this.count,
    required this.onlyHidden,
    required this.onToggle,
    required this.onShowAll,
  });

  final int count;
  final bool onlyHidden;
  final ValueChanged<bool> onToggle;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          FilterChip(
            label: Text('Ocultas no mapa ($count)'),
            selected: onlyHidden,
            onSelected: onToggle,
          ),
          const Spacer(),
          TextButton(
            onPressed: onShowAll,
            child: Text(
              'Mostrar todas',
              style: TextStyle(
                color: context.themeAccent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
