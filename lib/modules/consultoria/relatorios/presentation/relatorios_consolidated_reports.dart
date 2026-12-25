part of 'relatorios_page.dart';

/// Aba Consolidados — Resumo, Histórico e combinação cronológica por produtor.
class _ConsolidatedReportsSection extends ConsumerWidget {
  final DateFormat dateFormat;
  final String? selectedProducerClientId;
  final ValueChanged<String> onProducerSelected;

  const _ConsolidatedReportsSection({
    required this.dateFormat,
    required this.selectedProducerClientId,
    required this.onProducerSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final producerScope = _watchRelatoriosProducerScope(ref);
    final relatoriosAsync = ref.watch(_relatoriosTecnicosListProvider);
    final occurrencesAsync = ref.watch(occurrencesListProvider);
    final marketingAsync = ref.watch(marketingCaseReportsListProvider);

    if (relatoriosAsync.isLoading && !relatoriosAsync.hasValue) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: const [
          _SectionLoading(title: 'Relatórios Consolidados'),
          SizedBox(height: kFabSafeArea),
        ],
      );
    }
    if (relatoriosAsync.hasError && !relatoriosAsync.hasValue) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _SectionError(
            title: 'Relatórios Consolidados',
            onRetry: () => ref.invalidate(_relatoriosTecnicosListProvider),
          ),
          const SizedBox(height: kFabSafeArea),
        ],
      );
    }

    final relatorios =
        relatoriosAsync.valueOrNull ?? const <RelatorioTecnico>[];
    final allOccurrences = _scopeRelatoriosOccurrences(
      producerScope,
      occurrencesAsync.valueOrNull ?? const <Occurrence>[],
    );
    final allMarketing =
        marketingAsync.valueOrNull ?? const <MarketingCaseReportSnapshot>[];
    final producerCounts = _producerCountsFromIds([
      ...relatorios.map((r) => r.clientId),
      ...allOccurrences.map((o) => o.clientId),
      ...allMarketing.map((c) => c.clientId),
    ]);
    final producerIds = producerCounts.keys.toList()..sort();
    final effectiveClientId = resolveRelatoriosProducerClientId(
      selectedClientId: selectedProducerClientId,
      routeClientId: _relatoriosRouteClienteId(context),
      producerIds: producerIds,
    );
    final scopedVisits = producerIds.isEmpty
        ? relatorios
        : effectiveClientId == null
        ? const <RelatorioTecnico>[]
        : relatorios
              .where((report) => report.clientId == effectiveClientId)
              .toList();
    final scopedOccurrences = effectiveClientId == null
        ? const <Occurrence>[]
        : _sortOccurrencesByCreatedAt(
            allOccurrences
                .where((o) => o.clientId == effectiveClientId)
                .toList(),
          );
    final scopedMarketing = effectiveClientId == null
        ? const <MarketingCaseReportSnapshot>[]
        : allMarketing
              .where((item) => item.clientId == effectiveClientId)
              .toList();
    // Talhões e fazendas também vêm das ocorrências (pelo ponto no mapa).
    final placeIndex = effectiveClientId == null
        ? _OccurrencePlaceIndex.empty
        : ref
                  .watch(
                    _occurrencePlaceIndexProvider(
                      _occurrencePlaceRequest(
                        effectiveClientId,
                        scopedOccurrences,
                      ),
                    ),
                  )
                  .valueOrNull ??
              _OccurrencePlaceIndex.empty;
    final occurrenceFields = _occurrencePlaceFields(placeIndex);
    final occurrenceFarms = _occurrencePlaceFarmNames(placeIndex);
    final hasProperty =
        scopedVisits.any((report) => report.farmName.trim().isNotEmpty) ||
        occurrenceFarms.isNotEmpty;
    final hasAnySource =
        relatorios.isNotEmpty ||
        allOccurrences.isNotEmpty ||
        allMarketing.isNotEmpty;
    final needsProducerPick =
        producerIds.length > 1 && effectiveClientId == null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Text(
            'Relatórios Consolidados',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
              color: context.premiumTextSecondary,
            ),
          ),
        ),
        if (!hasAnySource)
          _PremiumEmptyState(
            message:
                'Nada para consolidar ainda. Registre visitas e elas aparecem aqui.',
            ctaLabel: 'Abrir mapa',
            onCta: () => context.go(AppRoutes.map),
          )
        else ...[
          _relatoriosProducerSelectorBlock(
            context: context,
            producerIds: producerIds,
            itemCounts: producerCounts,
            effectiveClientId: effectiveClientId,
            onSelected: onProducerSelected,
          ),
          if (needsProducerPick)
            const _PremiumEmptyState(message: 'Escolha o produtor.')
          else if (effectiveClientId == null)
            const _PremiumEmptyState(message: 'Nada vinculado a um produtor.')
          else ...[
            _GeneratedReportCard(
              leading: _relatoriosReportIconBadge(
                icon: SFIcons.business,
                accent: const Color(0xFF2C5564),
              ),
              eyebrow: '',
              title: 'Resumo da Propriedade',
              subtitle: _propertySubtitle(
                scopedVisits,
                occurrenceFields,
                occurrenceFarms,
              ),
              date: '',
              statusLabel: hasProperty ? '' : null,
              enabled: hasProperty,
              buildPayload: () => _buildPropertySummaryPayload(
                ref,
                scopedVisits,
                effectiveClientId,
                occurrenceFields: occurrenceFields,
                occurrenceFarmName: occurrenceFarms.firstOrNull,
              ),
            ),
            _GeneratedReportCard(
              leading: _relatoriosReportIconBadge(
                icon: SFIcons.calendar,
                accent: context.themeAccent,
              ),
              eyebrow: '',
              title: 'Histórico de Visitas',
              subtitle: scopedVisits.length == 1
                  ? '1 visita'
                  : '${scopedVisits.length} visitas',
              date: '',
              statusLabel: scopedVisits.isNotEmpty ? '' : null,
              enabled: scopedVisits.isNotEmpty,
              buildPayload: () => _buildVisitHistoryPayload(
                ref,
                scopedVisits,
                effectiveClientId,
              ),
            ),
            _CombinedEventsLoader(
              clientId: effectiveClientId,
              dateFormat: dateFormat,
              visits: scopedVisits,
              occurrences: scopedOccurrences,
              marketing: scopedMarketing,
            ),
          ],
        ],
        const SizedBox(height: kFabSafeArea),
      ],
    );
  }

  String _propertySubtitle(
    List<RelatorioTecnico> relatorios,
    List<FieldSummary> occurrenceFields,
    List<String> occurrenceFarms,
  ) {
    final farms = {
      for (final report in relatorios)
        if (_isNamedFarm(report.farmName)) report.farmName.trim(),
      ...occurrenceFarms,
    };
    final talhoes = {
      for (final report in relatorios)
        for (final talhao in report.talhoes) talhao.talhaoId,
      for (final field in occurrenceFields) field.id,
    };
    final farmLabel = farms.length == 1 ? 'propriedade' : 'propriedades';
    final talhaoLabel = talhoes.length == 1 ? 'talhão' : 'talhões';
    return '${farms.length} $farmLabel, ${talhoes.length} $talhaoLabel';
  }
}

/// Talhões do catálogo onde caiu ao menos uma ocorrência.
List<FieldSummary> _occurrencePlaceFields(_OccurrencePlaceIndex index) {
  final ids = {
    for (final place in index.places.values)
      if (place.isKnown) place.fieldId!.trim(),
  };
  return [
    for (final field in index.catalog.fields)
      if (ids.contains(field.id.trim())) field,
  ];
}

List<String> _occurrencePlaceFarmNames(_OccurrencePlaceIndex index) {
  final ids = {
    for (final place in index.places.values)
      if (place.farmId?.trim().isNotEmpty == true) place.farmId!.trim(),
  };
  return [
    for (final farm in index.catalog.farms)
      if (ids.contains(farm.id.trim()) && farm.name.trim().isNotEmpty)
        farm.name.trim(),
  ];
}

/// Visita sem fazenda grava este texto (visit_completion_observer, módulo
/// map). Não é uma propriedade e não entra na contagem.
const _kUnidentifiedFarmName = 'Fazenda não identificada';

bool _isNamedFarm(String name) {
  final trimmed = name.trim();
  return trimmed.isNotEmpty && trimmed != _kUnidentifiedFarmName;
}
