part of 'relatorios_page.dart';

// Capítulos de evolução do relatório combinado (ADR-084).

/// Período padrão dos gráficos de evolução no combinado.
const int kCombinedEvolutionDays = 30;

const Color _evolutionAccent = Color(0xFF20883A);

Future<EvolutionReportData> _loadEvolutionForKey(
  WidgetRef ref,
  String clientId,
  EvolutionChapterKey key,
) {
  return loadEvolutionReportData(
    occurrences: ref.read(occurrenceReadProvider),
    fields: ref.read(iFieldLookupProvider),
    farms: ref.read(iFarmLookupProvider),
    ndvi: _tryReadContract(() => ref.read(ndviSeriesLookupProvider)),
    clientId: clientId,
    period: key.period,
    onlyFieldId: key.kind == EvolutionChapterKind.field ? key.targetId : null,
  );
}

/// Capítulo de evolução a partir da chave salva: talhão e período voltam
/// iguais, o gráfico é recalculado (ADR-084).
_CombinedReportEvent _evolutionEventForKey(
  EvolutionChapterKey key, {
  required String clientId,
  String? title,
}) {
  final isField = key.kind == EvolutionChapterKind.field;
  final range = EvolutionChapterHtml.periodLine(key.period);
  return _CombinedReportEvent(
    key: key.value,
    kind: isField ? 'evolucao' : 'pressao',
    occurredAt: key.period.end,
    title: title ?? (isField ? 'Evolução do talhão' : 'Pressão de pragas'),
    subtitle: range,
    detail: isField
        ? 'NDVI, ocorrências e ritmo da safra · $range'
        : 'Barras por semana e mapa de calor · $range',
    accent: _evolutionAccent,
    defaultSelected: false,
    resolveTitle: title != null || !isField
        ? null
        : (ref) async {
            try {
              final field = await ref
                  .read(iFieldLookupProvider)
                  .findById(key.targetId);
              final name = field?.name.trim() ?? '';
              return name.isEmpty ? 'Evolução do talhão' : 'Evolução · $name';
            } catch (_) {
              return 'Evolução do talhão';
            }
          },
    buildFragment: (ref) async {
      try {
        final data = await _loadEvolutionForKey(ref, clientId, key);
        return isField
            ? EvolutionChapterHtml.field(
                data.seriesFor(key.targetId),
                key.period,
              )
            : EvolutionChapterHtml.pressure(data);
      } catch (error) {
        return '<p class="sf-muted">'
            '${RelatorioHtmlRenderer.escapeHtml(userFacingError(error, action: 'Não deu para montar a evolução'))}'
            '</p>';
      }
    },
  );
}

/// Capítulos de evolução dos últimos [kCombinedEvolutionDays] dias: um da
/// pressão do cliente e um por talhão com registro. Falha → nenhum.
Future<List<_CombinedReportEvent>> _evolutionEventsForProducer(
  WidgetRef ref,
  String clientId,
) async {
  try {
    final period = EvolutionPeriod.lastDays(
      kCombinedEvolutionDays,
      end: DateTime.now(),
    );
    final data = await loadEvolutionReportData(
      occurrences: ref.read(occurrenceReadProvider),
      fields: ref.read(iFieldLookupProvider),
      farms: ref.read(iFarmLookupProvider),
      clientId: clientId,
      period: period,
    );
    if (data.series.isEmpty) return const [];
    final hasPest = data.currentTotals.values.any((value) => value > 0);
    return [
      if (hasPest)
        _evolutionEventForKey(
          EvolutionChapterKey(
            kind: EvolutionChapterKind.pressure,
            targetId: clientId,
            period: period,
          ),
          clientId: clientId,
          title: 'Pressão de pragas · $kCombinedEvolutionDays dias',
        ),
      for (final series in data.series)
        _evolutionEventForKey(
          EvolutionChapterKey(
            kind: EvolutionChapterKind.field,
            targetId: series.fieldId,
            period: period,
          ),
          clientId: clientId,
          title: 'Evolução · ${series.fieldName}',
        ),
    ];
  } catch (_) {
    return const [];
  }
}
