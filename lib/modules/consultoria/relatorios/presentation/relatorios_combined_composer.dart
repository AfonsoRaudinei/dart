part of 'relatorios_page.dart';

class _CombinedReportEvent {
  final String key;
  final String kind;
  final DateTime occurredAt;
  final String title;
  final String subtitle;
  final String detail;

  /// Null = só texto (REGRA-ICON-1: capítulos novos não ganham ícone).
  final IconData? icon;
  final Color accent;
  final Future<String> Function(WidgetRef ref) buildFragment;
  final List<String> aliasKeys;
  final String place;

  /// Título lido na hora de gerar (capítulo salvo de um talhão).
  final Future<String> Function(WidgetRef ref)? resolveTitle;

  const _CombinedReportEvent({
    required this.key,
    required this.kind,
    required this.occurredAt,
    required this.title,
    required this.subtitle,
    this.detail = '',
    this.icon,
    required this.accent,
    required this.buildFragment,
    this.aliasKeys = const [],
    this.place = '',
    this.resolveTitle,
  });
}

List<_CombinedReportEvent> _assembleCombinedEvents({
  required List<RelatorioTecnico> visits,
  required List<Occurrence> occurrences,
  required List<MarketingCaseReportSnapshot> marketing,
  required Color visitAccent,
  Map<String, ({String detail, String place})> occurrenceDetails = const {},
}) {
  final events = <_CombinedReportEvent>[
    for (final report in visits)
      _CombinedReportEvent(
        key: 'visita:${report.id}',
        kind: 'visita',
        occurredAt: report.periodStart,
        title: (report.title?.trim().isNotEmpty == true)
            ? report.title!.trim()
            : report.farmName,
        subtitle: report.farmName,
        detail: _visitEventDetail(report),
        place: _visitEventPlace(report),
        icon: SFIcons.calendar,
        accent: visitAccent,
        buildFragment: (ref) =>
            buildRelatorioVisitHtml(ref, report, asFragment: true),
      ),
    for (final occurrence in collapseOccurrencePinCards(
      occurrences,
      oldestFirst: false,
    ))
      _CombinedReportEvent(
        key: occurrencePinReportChapterKey(occurrence),
        aliasKeys: occurrencePinReportLegacyChapterKeys(
          occurrence,
          occurrences,
        ),
        kind: 'ocorrencia',
        occurredAt: occurrence.createdAt,
        title: _occurrenceCardTitle(occurrence),
        subtitle:
            _occurrencePinCardSubtitle(
              occurrence,
              pinRegistroCount:
                  occurrencePinReportCounts(
                    occurrences,
                  )[occurrenceReportCollapseKey(occurrence)] ??
                  1,
            ) ??
            'Ocorrência',
        detail: occurrenceDetails[occurrence.id]?.detail ?? '',
        place: occurrenceDetails[occurrence.id]?.place ?? '',
        icon: _relatoriosOccurrenceCategoryIcon(occurrence.category),
        accent: _relatoriosOccurrenceCategoryColor(occurrence.category),
        buildFragment: (ref) =>
            _buildOccurrenceReportHtml(ref, occurrence, asFragment: true),
      ),
    for (final item in marketing)
      _CombinedReportEvent(
        key: 'mkt:${item.id}',
        kind: CombinadoHtmlRenderer.marketingKindFromTipo(item.tipo),
        occurredAt: item.criadoEm,
        title: item.produtorFazenda,
        subtitle: _relatoriosMarketingTipoSectionTitle(item.tipo),
        detail: _marketingEventDetail(item),
        place: item.nomeTalhao?.trim() ?? '',
        icon: _relatoriosMarketingTipoIcon(item.tipo),
        accent: _relatoriosMarketingTipoColor(item.tipo),
        buildFragment: (ref) async {
          final branding = await _resolveReportBrandingContext(
            ref,
            fallbackConsultantName: item.nomeVendedor ?? 'Equipe técnica',
            fallbackConsultantRole: 'Consultoria',
          );
          final bundle = await ref
              .read(marketingCaseReportsLookupProvider)
              .buildExportBundle(
                item.id,
                fallbackConsultantName: item.nomeVendedor ?? 'Equipe técnica',
                fallbackConsultantRole: 'Consultoria',
                reportBrandName: branding.brandName,
                reportLogoPath: branding.logoPath,
                consultantName: branding.consultantName,
                consultantRole: branding.consultantRole,
                asFragment: true,
              );
          return bundle.html;
        },
      ),
  ];
  events.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  return events;
}

Future<List<_CombinedReportEvent>> _combinedEventsForProducer({
  required BuildContext context,
  required WidgetRef ref,
  required String clientId,
  required bool Function() isAlive,
  required List<RelatorioTecnico> visits,
  required List<Occurrence> occurrences,
  required List<MarketingCaseReportSnapshot> marketing,
}) async {
  final details = <String, ({String detail, String place})>{};
  for (final occurrence in occurrences) {
    if (!isAlive()) break;
    try {
      details[occurrence.id] = await _occurrenceEventDetail(ref, occurrence);
    } catch (_) {
      details[occurrence.id] = (detail: '', place: '');
    }
  }
  if (!context.mounted) return const [];
  final visitAccent = context.themeAccent;
  final evolution = isAlive()
      ? await _evolutionEventsForProducer(ref, clientId)
      : const <_CombinedReportEvent>[];
  final events = [
    ..._assembleCombinedEvents(
      visits: visits,
      occurrences: occurrences,
      marketing: marketing,
      visitAccent: visitAccent,
      occurrenceDetails: details,
    ),
    ...evolution,
  ];
  events.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  return events;
}

class _CombinedEventsLoader extends ConsumerStatefulWidget {
  final String clientId;
  final DateFormat dateFormat;
  final List<RelatorioTecnico> visits;
  final List<Occurrence> occurrences;
  final List<MarketingCaseReportSnapshot> marketing;

  const _CombinedEventsLoader({
    required this.clientId,
    required this.dateFormat,
    required this.visits,
    required this.occurrences,
    required this.marketing,
  });

  @override
  ConsumerState<_CombinedEventsLoader> createState() =>
      _CombinedEventsLoaderState();
}

class _CombinedEventsLoaderState extends ConsumerState<_CombinedEventsLoader> {
  List<_CombinedReportEvent> _events = const [];
  bool _ready = false;
  bool _initialEventsBuilt = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialEventsBuilt) {
      _initialEventsBuilt = true;
      _events = _assembleFromWidget();
      _ready = true;
    }
  }

  @override
  void didUpdateWidget(covariant _CombinedEventsLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_sourceSignature(oldWidget) == _sourceSignature(widget)) return;
    _events = _assembleFromWidget();
    _ready = true;
    _load();
  }

  List<_CombinedReportEvent> _assembleFromWidget() {
    return _assembleCombinedEvents(
      visits: widget.visits,
      occurrences: widget.occurrences,
      marketing: widget.marketing,
      visitAccent: context.themeAccent,
    );
  }

  String _sourceSignature(_CombinedEventsLoader source) {
    final visits = source.visits
        .map(
          (report) =>
              '${report.id}|${report.farmName}|${report.title}|${report.talhoes.map((t) => '${t.nomeTalhao}:${t.cultura}').join(',')}',
        )
        .join(';');
    final occurrences = source.occurrences
        .map(
          (item) =>
              '${item.id}|${item.updatedAt.toIso8601String()}|${item.description}|${item.cultivar}|${item.estadioFenologico}|${item.type}|${item.lat}|${item.long}',
        )
        .join(';');
    final marketing = source.marketing
        .map(
          (item) =>
              '${item.id}|${item.produtoUtilizado}|${item.nomeTalhao}|${item.localizacaoTexto}|${item.produtorFazenda}',
        )
        .join(';');
    return '${source.clientId}#$visits#$occurrences#$marketing';
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final events = await _combinedEventsForProducer(
        context: context,
        ref: ref,
        clientId: widget.clientId,
        isAlive: () => mounted && generation == _generation,
        visits: widget.visits,
        occurrences: widget.occurrences,
        marketing: widget.marketing,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _events = events;
        _ready = true;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _ready = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();
    return _CombinedReportsComposer(
      clientId: widget.clientId,
      dateFormat: widget.dateFormat,
      events: _events,
    );
  }
}

class _SavedChapterRow {
  final String key;
  final String title;
  final String subtitle;

  const _SavedChapterRow({
    required this.key,
    required this.title,
    required this.subtitle,
  });
}

class _CombinedReportsComposer extends ConsumerStatefulWidget {
  final String clientId;
  final DateFormat dateFormat;
  final List<_CombinedReportEvent> events;

  const _CombinedReportsComposer({
    required this.clientId,
    required this.dateFormat,
    required this.events,
  });

  @override
  ConsumerState<_CombinedReportsComposer> createState() =>
      _CombinedReportsComposerState();
}

class _CombinedReportsComposerState
    extends ConsumerState<_CombinedReportsComposer> {
  late Set<String> _selected;
  final List<({Set<String> selected, CombinedWeek? week})> _undoStack = [];
  CombinedWeek? _week;
  bool _saving = false;

  // Nada vem marcado: quem combina escolhe o que entra.
  @override
  void initState() {
    super.initState();
    _selected = <String>{};
  }

  @override
  void didUpdateWidget(covariant _CombinedReportsComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clientId != widget.clientId) {
      _undoStack.clear();
      _week = null;
      _selected = <String>{};
      return;
    }
    final keys = widget.events.map((event) => event.key).toSet();
    _selected = _selected.intersection(keys);
  }

  void _toggle(String key) {
    _pushUndo();
    setState(() {
      if (!_selected.remove(key)) {
        _selected.add(key);
      }
    });
  }

  void _pushUndo() {
    _undoStack.add((selected: Set<String>.of(_selected), week: _week));
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final previous = _undoStack.removeLast();
    setState(() {
      _selected = previous.selected;
      _week = previous.week;
    });
  }

  void _clear() {
    if (_selected.isEmpty) return;
    _pushUndo();
    setState(() => _selected = <String>{});
  }

  void _selectAllVisible() {
    _pushUndo();
    setState(() => _selected.addAll(_visibleEvents.map((event) => event.key)));
  }

  List<_CombinedReportEvent> get _visibleEvents {
    final week = _week;
    if (week == null) return widget.events;
    return widget.events
        .where((event) => week.contains(event.occurredAt))
        .toList();
  }

  List<_CombinedReportEvent> get _selectedEvents =>
      _visibleEvents.where((event) => _selected.contains(event.key)).toList();

  void _setWeek(CombinedWeek? week) {
    if (week == _week) return;
    _pushUndo();
    setState(() => _week = week);
  }

  Future<void> _saveCombination() async {
    if (_saving || _selectedEvents.length < 2) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(relatorioCombinadoRepositoryProvider)
          .insert(
            clientId: widget.clientId,
            chapterKeys: _selectedEvents.map((event) => event.key).toList(),
          );
      ref.invalidate(relatoriosCombinadosProvider(widget.clientId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Combinado salvo'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userFacingError(error, action: 'Erro ao salvar combinado'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  _CombinedReportEvent? _eventForChapterKey(String key) {
    for (final event in widget.events) {
      if (event.key == key || event.aliasKeys.contains(key)) return event;
    }
    final evolution = EvolutionChapterKey.parse(key);
    if (evolution != null) {
      return _evolutionEventForKey(evolution, clientId: widget.clientId);
    }
    return null;
  }

  Future<_GeneratedReportPayload> _payloadForSaved(RelatorioCombinado saved) {
    final selected = <_CombinedReportEvent>[];
    final seen = <String>{};
    for (final key in saved.chapterKeys) {
      final event = _eventForChapterKey(key);
      if (event == null || !seen.add(event.key)) continue;
      selected.add(event);
    }
    return _buildCombinedReportPayload(
      ref,
      clientId: widget.clientId,
      selected: selected,
      combinadoId: saved.id,
    );
  }

  HtmlReportViewerActions _actionsFor(RelatorioCombinado saved) {
    return HtmlReportViewerActions(
      onManageChapters: (viewerContext) =>
          _onManageChapters(viewerContext, saved),
      onDelete: (_) => _softDeleteSaved(saved),
      deleteDialogTitle: 'Excluir este combinado?',
      deleteDialogMessage: 'Os relatórios de origem permanecem.',
    );
  }

  Future<bool> _softDeleteSaved(RelatorioCombinado saved) async {
    await ref.read(relatorioCombinadoRepositoryProvider).softDelete(saved.id);
    ref.invalidate(relatoriosCombinadosProvider(widget.clientId));
    return true;
  }

  List<_SavedChapterRow> _chapterRows(RelatorioCombinado saved) {
    final rows = <_SavedChapterRow>[];
    final seen = <String>{};
    for (final key in saved.chapterKeys) {
      final event = _eventForChapterKey(key);
      final rowKey = event?.key ?? key;
      if (!seen.add(rowKey)) continue;
      rows.add(
        _SavedChapterRow(
          key: rowKey,
          title: event?.title ?? key,
          subtitle: _chapterSubtitle(rowKey, event),
        ),
      );
    }
    return rows;
  }

  Future<RelatorioCombinado?> _removeSavedChapter(
    RelatorioCombinado saved,
    String key,
  ) async {
    final event = _eventForChapterKey(key);
    final keys = <String>{
      key,
      if (event != null) event.key,
      ...?event?.aliasKeys,
    };
    final repo = ref.read(relatorioCombinadoRepositoryProvider);
    RelatorioCombinado? updated = saved;
    for (final chapterKey in saved.chapterKeys) {
      if (!keys.contains(chapterKey)) continue;
      updated = await repo.removeChapter(saved.id, chapterKey);
      if (updated == null) return null;
    }
    return updated;
  }

  String _chapterSubtitle(String key, _CombinedReportEvent? event) {
    if (event != null) {
      final kind = CombinadoHtmlRenderer.kindLabel(event.kind);
      final date = widget.dateFormat.format(event.occurredAt.toLocal());
      return '$kind · $date';
    }
    if (key.startsWith('visita:')) {
      return CombinadoHtmlRenderer.kindLabel('visita');
    }
    if (key.startsWith('ocorrencia:')) {
      return CombinadoHtmlRenderer.kindLabel('ocorrencia');
    }
    if (key.startsWith('mkt:')) return 'Marketing';
    final evolution = EvolutionChapterKey.parse(key);
    if (evolution != null) {
      final kind = evolution.kind == EvolutionChapterKind.field
          ? 'evolucao'
          : 'pressao';
      return '${CombinadoHtmlRenderer.kindLabel(kind)} · '
          '${EvolutionChapterHtml.periodLine(evolution.period)}';
    }
    return '';
  }

  Future<String?> _pickChapterToRemove(
    BuildContext viewerContext,
    RelatorioCombinado saved,
  ) {
    final v = SoloForteSheetVisuals.of(context);
    final rows = _chapterRows(saved);
    return showSoloForteSheet<String>(
      context: viewerContext,
      builder: (sheetContext) {
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(
                'Sumário',
                style: TextStyle(
                  color: v.titleColor,
                  fontSize: v.titleFontSize,
                  fontWeight: v.titleWeight,
                ),
              ),
              const SizedBox(height: 12),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: v.titleColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (row.subtitle.isNotEmpty)
                              Text(
                                row.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: v.subtitleColor,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      TextButton(
                        key: ValueKey('tirar-${row.key}'),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: sheetContext,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Tirar deste combinado?'),
                              content: const Text('Sai só desta combinação.'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(false),
                                  child: const Text('Cancelar'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(true),
                                  child: const Text('Tirar'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true && sheetContext.mounted) {
                            Navigator.of(sheetContext).pop(row.key);
                          }
                        },
                        child: const Text('Tirar'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pushCombinedViewer(
    BuildContext hostContext,
    RelatorioCombinado saved,
  ) async {
    final bodyBuilder = ref.read(htmlReportViewerBodyBuilderProvider);
    final payload = await _payloadForSaved(saved);
    if (!hostContext.mounted) return;
    await Navigator.of(hostContext).push(
      MaterialPageRoute(
        builder: (_) => HtmlReportViewer(
          title: payload.title,
          htmlContent: payload.html,
          fileBaseName: payload.fileBaseName,
          jsonData: payload.json,
          csvData: payload.csv,
          bodyBuilder: bodyBuilder,
          enableWhatsAppShareLink: true,
          actions: _actionsFor(saved),
        ),
      ),
    );
  }

  Future<void> _onManageChapters(
    BuildContext viewerContext,
    RelatorioCombinado saved,
  ) async {
    final key = await _pickChapterToRemove(viewerContext, saved);
    if (key == null || !mounted) return;
    final updated = await _removeSavedChapter(saved, key);
    ref.invalidate(relatoriosCombinadosProvider(widget.clientId));
    if (!viewerContext.mounted) return;
    final hostContext = context;
    Navigator.of(viewerContext).pop();
    if (updated == null || !hostContext.mounted) return;
    unawaited(_pushCombinedViewer(hostContext, updated));
  }

  @override
  Widget build(BuildContext context) {
    final savedAsync = ref.watch(relatoriosCombinadosProvider(widget.clientId));
    final saved = savedAsync.valueOrNull ?? const <RelatorioCombinado>[];
    if (widget.events.isEmpty && saved.isEmpty) {
      if (savedAsync.isLoading) return const SizedBox.shrink();
      return const _PremiumEmptyState(
        message: 'Nenhum relatório deste produtor para combinar.',
      );
    }

    final visibleEvents = _visibleEvents;
    final selectedCount = _selectedEvents.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.events.isNotEmpty) ...[
          _RelatoriosSectionLabel(
            icon: SFIcons.layers,
            iconColor: const Color(0xFF2C5564),
            title: 'Combinar relatórios',
            count: widget.events.length,
          ),
          if (saved.isNotEmpty) _savedSection(saved),
          CombinedWeekFilter(week: _week, onChanged: _setWeek),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  icon: const Icon(SFIcons.undo, size: 18),
                  label: const Text('Desfazer'),
                ),
                if (selectedCount < visibleEvents.length)
                  TextButton(
                    onPressed: _selectAllVisible,
                    child: const Text('Marcar todos'),
                  )
                else
                  TextButton(onPressed: _clear, child: const Text('Limpar')),
                const Spacer(),
                Text(
                  selectedCount == 1 ? '1 marcado' : '$selectedCount marcados',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.premiumTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (visibleEvents.isEmpty)
            const _PremiumEmptyState(message: 'Nada registrado nesta semana.')
          else
            ...visibleEvents.map(_eventTile),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: selectedCount < 2 || _saving ? null : _saveCombination,
              child: Text(
                selectedCount < 2
                    ? 'Marque 2 ou mais para combinar'
                    : 'Combinar $selectedCount em um relatório',
              ),
            ),
          ),
        ] else ...[
          _savedSection(saved),
          const _PremiumEmptyState(
            message: 'Nenhum relatório deste produtor para combinar.',
          ),
        ],
      ],
    );
  }

  Widget _savedSection(List<RelatorioCombinado> saved) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RelatoriosSectionLabel(
          icon: SFIcons.layers,
          iconColor: const Color(0xFF2C5564),
          title: 'Combinados salvos',
          count: saved.length,
        ),
        for (final item in saved)
          _GeneratedReportCard(
            leading: _relatoriosReportIconBadge(
              icon: SFIcons.layers,
              accent: const Color(0xFF2C5564),
            ),
            eyebrow: '',
            title: _savedPeriodTitle(item),
            subtitle: _savedSubtitle(item),
            date: '',
            statusLabel: '',
            enabled: true,
            viewerActions: _actionsFor(item),
            buildPayload: () => _payloadForSaved(item),
          ),
      ],
    );
  }

  /// "29/10/2026 a 16/11/2026": o período dos relatórios, não o dia do save.
  String _savedPeriodTitle(RelatorioCombinado saved) {
    final dates = [
      for (final key in saved.chapterKeys)
        if (_eventForChapterKey(key) case final event?) event.occurredAt,
    ]..sort();
    if (dates.isEmpty) return saved.title;
    final first = widget.dateFormat.format(dates.first.toLocal());
    final last = widget.dateFormat.format(dates.last.toLocal());
    return first == last ? first : '$first a $last';
  }

  String _savedSubtitle(RelatorioCombinado saved) {
    final count = _chapterRows(saved).length;
    final savedAt = widget.dateFormat.format(saved.updatedAt.toLocal());
    return '${count == 1 ? '1 relatório' : '$count relatórios'} · salvo em $savedAt';
  }

  Widget _eventTile(_CombinedReportEvent event) {
    final checked = _selected.contains(event.key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: ValueKey(event.key),
        color: context.premiumSurface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _toggle(event.key),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                if (event.icon case final icon?) ...[
                  _relatoriosReportIconBadge(
                    icon: icon,
                    accent: event.accent,
                    size: 40,
                  ),
                  const SizedBox(width: 10),
                ] else
                  const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.premiumTextPrimary,
                        ),
                      ),
                      Text(
                        '${CombinadoHtmlRenderer.kindLabel(event.kind)} · ${widget.dateFormat.format(event.occurredAt.toLocal())}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.premiumTextSecondary,
                        ),
                      ),
                      if (event.detail.trim().isNotEmpty)
                        Text(
                          event.detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.premiumTextSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                IgnorePointer(
                  child: Checkbox(value: checked, onChanged: (_) {}),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
