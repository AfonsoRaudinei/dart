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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$error')),
    );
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
            (current) => applyOccurrenceFormEdit(current, data).copyWith(
              groupId: current.groupId ?? groupId,
            ),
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
  });

  final String groupId;
  final String currentOccurrenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(occurrenceGroupHistoryProvider(groupId));
    return historyAsync.when(
      data: (items) {
        if (items.length <= 1) return const SizedBox.shrink();
        final v = SoloForteSheetVisuals.of(context);
        return Padding(
          padding: const EdgeInsets.only(top: 12),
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
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OccurrenceHistoryListTile(
                    occurrence: item,
                    isCurrent: item.id == currentOccurrenceId,
                    onTap: () {
                      if (item.id == currentOccurrenceId) return;
                      Navigator.of(context).pop();
                      OccurrenceDetailSheet.show(context, item);
                    },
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