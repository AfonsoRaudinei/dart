part of 'occurrence_detail_sheet.dart';

Future<void> openOccurrenceContinuationSheet(
  BuildContext context,
  WidgetRef ref,
  Occurrence live,
) async {
  final coords = live.getCoordinates();
  if (coords == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Sem ponto no mapa no pin raiz. Edite a posição antes de continuar.',
        ),
      ),
    );
    return;
  }

  final navigator = Navigator.of(context);
  final sheetHostContext = navigator.context;
  final repository = ref.read(occurrenceRepositoryProvider);
  final controller = ref.read(occurrenceControllerProvider);
  final container = ProviderScope.containerOf(context, listen: false);

  late final String continuationId;
  try {
    continuationId = await controller.createContinuationOccurrence(live.id);
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$error')));
    return;
  }

  navigator.pop();
  if (!sheetHostContext.mounted) return;

  final fallbackLat = coords['lat']!;
  final fallbackLng = coords['long']!;
  final groupId = resolveOccurrenceGroupId(live);

  await showSoloForteSheet<void>(
    context: sheetHostContext,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => FractionallySizedBox(
      heightFactor: 0.92,
      child: OccurrenceCreationSheet(
        latitude: fallbackLat,
        longitude: fallbackLng,
        continuationOccurrenceId: continuationId,
        continuationClientId: live.clientId,
        onCancel: () => Navigator.of(sheetContext).pop(),
        onConfirm: (data) async {
          final seed = Occurrence(
            id: continuationId,
            type: 'Média',
            description: '',
            createdAt: DateTime.now(),
            groupId: groupId,
          );
          final saved = await updateLiveOccurrence(
            repository,
            seed,
            (current) => applyOccurrenceFormEdit(
              current,
              data,
            ).copyWith(groupId: current.groupId ?? groupId),
          );
          container.invalidate(occurrencesListProvider);
          container.invalidate(occurrenceGroupHistoryProvider(groupId));
          if (!sheetContext.mounted) return;
          if (!saved) {
            ScaffoldMessenger.maybeOf(sheetContext)?.showSnackBar(
              const SnackBar(content: Text(kOccurrenceDeletedMessage)),
            );
          }
          Navigator.of(sheetContext).pop();
        },
      ),
    ),
  );
}

class OccurrenceGroupHistoryBlock extends ConsumerWidget {
  const OccurrenceGroupHistoryBlock({
    super.key,
    required this.groupId,
    required this.currentOccurrenceId,
    this.readOnly = false,
    this.onEdit,
    this.onDelete,
  });

  final String groupId;
  final String currentOccurrenceId;
  final bool readOnly;

  /// Editar um registro do pin sem sair da ficha para procurá-lo.
  final void Function(Occurrence occurrence)? onEdit;

  /// Excluir um registro do pin; recebe quantos outros continuam no pin.
  final void Function(Occurrence occurrence, int othersInPin)? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(occurrenceGroupHistoryProvider(groupId));
    return historyAsync.when(
      data: (items) {
        if (items.length <= 1) return const SizedBox.shrink();
        final v = SoloForteSheetVisuals.of(context);
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  'Histórico deste pin',
                  style: TextStyle(
                    color: v.titleColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OccurrenceHistoryListTile(
                        occurrence: item,
                        isCurrent: item.id == currentOccurrenceId,
                        showCategoryIcon: false,
                        dateAsTitle: true,
                        onTap: () {
                          if (item.id == currentOccurrenceId) return;
                          Navigator.of(context).pop();
                          OccurrenceDetailSheet.show(context, item);
                        },
                      ),
                      // Só o registro selecionado mostra as ações; para agir
                      // em outro, toque nele primeiro.
                      if (item.id == currentOccurrenceId)
                        _HistoryItemActions(
                          onEdit: readOnly || onEdit == null
                              ? null
                              : () => onEdit!(item),
                          onDelete: readOnly || onDelete == null
                              ? null
                              : () => onDelete!(item, items.length - 1),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

/// Editar e Excluir logo abaixo do registro selecionado do pin.
class _HistoryItemActions extends StatelessWidget {
  const _HistoryItemActions({required this.onEdit, required this.onDelete});

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    const compact = VisualDensity(horizontal: -2, vertical: -2);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          const Spacer(),
          if (onEdit != null)
            TextButton(
              key: const ValueKey('history_item_edit'),
              style: TextButton.styleFrom(visualDensity: compact),
              onPressed: onEdit,
              child: Text('Editar', style: TextStyle(color: v.iconStroke)),
            ),
          if (onDelete != null)
            TextButton(
              key: const ValueKey('history_item_delete'),
              style: TextButton.styleFrom(visualDensity: compact),
              onPressed: onDelete,
              child: const Text(
                'Excluir',
                style: TextStyle(color: Color(0xFFFF3B30)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ações do pin (valem para todos os registros): nova ocorrência em destaque;
/// corrigir posição e ocultar do mapa, de uso raro, ficam no menu "Mais".
class _PinActionsRow extends ConsumerWidget {
  const _PinActionsRow({
    required this.occurrence,
    required this.isReadOnly,
    required this.hasMapPin,
    required this.allowPinCorrection,
    required this.cardBg,
    required this.cardRadius,
  });

  final Occurrence occurrence;
  final bool isReadOnly;
  final bool hasMapPin;
  final bool allowPinCorrection;
  final Color cardBg;
  final double cardRadius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = SoloForteSheetVisuals.of(context);
    final canCorrect =
        hasMapPin &&
        allowPinCorrection &&
        OccurrenceDetailSheet.occurrencePinCorrectionEligible(occurrence);
    final hidden = ref
        .watch(hiddenOccurrencesProvider)
        .contains(occurrenceSourceId(occurrence.id));
    final hasMenu = canCorrect || hasMapPin;
    if (isReadOnly && !hasMenu) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          if (!isReadOnly)
            Expanded(
              child: FilledButton(
                key: const ValueKey('pin_new_occurrence'),
                style: FilledButton.styleFrom(
                  backgroundColor: cardBg,
                  foregroundColor: v.iconStroke,
                  elevation: 0,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(cardRadius),
                    side: v.isIos
                        ? BorderSide(color: v.cardBorder)
                        : BorderSide.none,
                  ),
                ),
                onPressed: () =>
                    openOccurrenceContinuationSheet(context, ref, occurrence),
                child: const Text('Nova ocorrência neste pin'),
              ),
            )
          else
            const Spacer(),
          if (hasMenu)
            PopupMenuButton<String>(
              key: const ValueKey('pin_more_actions'),
              tooltip: 'Mais ações do pin',
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                child: Text(
                  'Mais',
                  style: TextStyle(color: v.iconStroke, fontSize: 15),
                ),
              ),
              onSelected: (value) {
                if (value == 'correct') {
                  launchOccurrencePinCorrectionSession(
                    context,
                    ref,
                    occurrence,
                  );
                } else if (value == 'hide') {
                  toggleOccurrenceHiddenFromMap(
                    context,
                    ref,
                    occurrence.id,
                    hidden: hidden,
                  );
                }
              },
              itemBuilder: (_) => [
                if (canCorrect)
                  const PopupMenuItem(
                    value: 'correct',
                    child: Text('Corrigir posição'),
                  ),
                if (hasMapPin)
                  PopupMenuItem(
                    value: 'hide',
                    child: Text(hidden ? 'Mostrar no mapa' : 'Ocultar do mapa'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
