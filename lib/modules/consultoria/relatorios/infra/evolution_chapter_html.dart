import '../../../../core/domain/field_evolution_aggregate.dart';
import '../../../../core/domain/field_evolution_series.dart';
import '../../../../core/domain/occurrence_pressure.dart';
import '../../../../core/html_templates/relatorio_html_renderer.dart';
import 'evolution_report_data.dart';
import 'evolution_svg_renderer.dart';

/// Miolo HTML dos capítulos de evolução (ADR-084). Sem dado = texto de
/// próximo passo; nada inventado.
class EvolutionChapterHtml {
  EvolutionChapterHtml._();

  static String _esc(String? value) => RelatorioHtmlRenderer.escapeHtml(value);

  static String _day(DateTime day) => RelatorioHtmlRenderer.formatDate(day);

  static String periodLine(EvolutionPeriod period) =>
      '${_day(period.start)} a ${_day(period.end)}';

  /// Capítulo de um talhão: NDVI + ocorrências, pinos e ritmo da safra.
  static String field(FieldEvolutionSeries? series, EvolutionPeriod period) {
    if (series == null) {
      return '<p class="sf-muted">Nenhuma ocorrência nem imagem NDVI '
          'neste talhão entre ${periodLine(period)}.</p>';
    }
    final info = [
      if (series.farmName != null) series.farmName!,
      if ((series.crop?.trim() ?? '').isNotEmpty) series.crop!.trim(),
      if (series.plantio != null) 'plantio ${_day(series.plantio!)}',
      if (series.emergencia != null) 'emergência ${_day(series.emergencia!)}',
    ].join(' · ');
    final out = StringBuffer()
      ..write('<section class="sf-section">')
      ..write('<h3 class="sf-section-title">NDVI e ocorrências</h3>')
      ..write(
        '<p class="sf-section-caption">${_esc(periodLine(period))}'
        '${info.isEmpty ? '' : ' · ${_esc(info)}'}</p>',
      )
      ..write('<figure class="sf-figure">')
      ..write(EvolutionSvgRenderer.timeline(series))
      ..write('</figure>');
    if (series.hasNdvi) {
      out.write(
        EvolutionSvgRenderer.legend([
          (EvolutionSvgRenderer.ndviColor, 'NDVI'),
          for (final level in [1, 2, 3])
            (
              EvolutionSvgRenderer.levelColor(level),
              'Ocorrência ${EvolutionSvgRenderer.levelLabel(level).toLowerCase()}',
            ),
        ]),
      );
    } else {
      out.write(
        '<p class="sf-caption">Sem imagem NDVI no aparelho neste período. '
        'As linhas marcam os dias com ocorrência.</p>',
      );
    }
    out.write('</section>');

    if (series.pins.isNotEmpty) {
      out
        ..write('<section class="sf-section">')
        ..write(
          '<h3 class="sf-section-title">Pontos acompanhados</h3>'
          '<div class="sf-sheet">',
        );
      for (final pin in series.pins) {
        final kind = pin.kind == null ? 'Ponto' : pestKindLabel(pin.kind!);
        final levels = pin.levels
            .map(
              (l) =>
                  '${_day(l.at)}: ${EvolutionSvgRenderer.levelLabel(l.level)}',
            )
            .join(' → ');
        out.write(
          '<div class="sf-row"><span class="sf-row-label">${_esc(kind)}</span>'
          '<span class="sf-row-value">${_esc(levels)}</span></div>',
        );
      }
      out.write('</div></section>');
    }

    out
      ..write('<section class="sf-section">')
      ..write('<h3 class="sf-section-title">Ritmo da safra</h3>');
    final rhythm = EvolutionSvgRenderer.rhythm(series);
    if (rhythm == null) {
      out.write(
        '<p class="sf-muted">'
        '${_esc(EvolutionSvgRenderer.rhythmMissingReason(series))}</p>',
      );
    } else {
      out
        ..write('<figure class="sf-figure">$rhythm</figure>')
        ..write(
          EvolutionSvgRenderer.legend([
            (EvolutionSvgRenderer.ndviColor, 'Estádio observado'),
            ('#AEAEB2', 'Esperado pelos dias após a emergência'),
          ]),
        );
    }
    out.write('</section>');
    return out.toString();
  }

  /// Capítulo da pressão do cliente: barras por semana, tendência e mapa de
  /// calor por talhão.
  static String pressure(EvolutionReportData data) {
    final perField = [
      for (final series in data.series) (series, weeklyPressure(series)),
    ];
    final merged = mergeEvolutionWeeks([for (final (_, w) in perField) w]);
    final hasPest = merged.any((week) => week.total > 0);
    final out = StringBuffer()
      ..write('<section class="sf-section">')
      ..write('<h3 class="sf-section-title">Pressão de pragas por semana</h3>')
      ..write(
        '<p class="sf-section-caption">${_esc(periodLine(data.period))} · '
        'comparado aos ${data.period.lengthDays} dias anteriores</p>',
      );
    if (!hasPest) {
      out
        ..write(
          '<p class="sf-muted">Nenhuma praga, doença ou daninha '
          'registrada neste período.</p>',
        )
        ..write('</section>');
      return out.toString();
    }
    out
      ..write('<figure class="sf-figure">')
      ..write(EvolutionSvgRenderer.weeklyPressure(merged))
      ..write('</figure>')
      ..write(
        EvolutionSvgRenderer.legend([
          for (final kind in kPestKindOrder)
            (EvolutionSvgRenderer.pestColor(kind), pestKindLabel(kind)),
        ]),
      )
      ..write('<div class="sf-sheet">');
    for (final kind in kPestKindOrder) {
      final now = data.currentTotals[kind] ?? 0;
      final before = data.previousTotals[kind] ?? 0;
      if (now == 0 && before == 0) continue;
      final arrow = now > before
          ? '↑'
          : now < before
          ? '↓'
          : '=';
      out.write(
        '<div class="sf-row"><span class="sf-row-label">'
        '${_esc(pestKindLabel(kind))}</span><span class="sf-row-value">'
        '$now $arrow período anterior $before</span></div>',
      );
    }
    out
      ..write('</div></section>')
      ..write('<section class="sf-section">')
      ..write(
        '<h3 class="sf-section-title">Pior nível por talhão e semana</h3>',
      )
      ..write('<figure class="sf-figure">')
      ..write(
        EvolutionSvgRenderer.heatmap([
          for (final (series, weeks) in perField)
            if (weeks.any((w) => w.total > 0)) (series.fieldName, weeks),
        ]),
      )
      ..write('</figure>')
      ..write(
        EvolutionSvgRenderer.legend([
          ('#E5E5EA', 'Sem registro'),
          (EvolutionSvgRenderer.levelColor(null), 'Sem nível'),
          for (final level in [1, 2, 3])
            (
              EvolutionSvgRenderer.levelColor(level),
              EvolutionSvgRenderer.levelLabel(level),
            ),
        ]),
      )
      ..write('</section>');
    return out.toString();
  }
}
