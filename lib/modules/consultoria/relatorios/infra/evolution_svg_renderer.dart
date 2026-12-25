import '../../../../core/domain/field_evolution_series.dart';
import '../../../../core/domain/occurrence_pressure.dart';
import '../../../../core/domain/soy_phenology.dart';
import '../../../../core/html_templates/relatorio_html_renderer.dart';

/// Gráficos da evolução do talhão em SVG inline (ADR-084).
///
/// Dart puro: sem Flutter, sem rede, sem captura de tela. Funciona no
/// WebView, no PDF (`printing`) e no link público. Mesma série e mesmas
/// cores do Resumo da lavoura.
class EvolutionSvgRenderer {
  EvolutionSvgRenderer._();

  static const double _w = 640;
  static const double _left = 44;
  static const double _right = 12;
  static const double _top = 22;

  static const String _textColor = '#6E6E73';
  static const String _gridColor = '#E5E5EA';

  /// NDVI e estádio observado: azul, como no Resumo da lavoura. Verde fica
  /// só para o nível baixo, para a legenda não confundir.
  static const String ndviColor = '#2F80ED';
  static const String _expectedColor = '#AEAEB2';
  static const String _font =
      "font-family:-apple-system,'Helvetica Neue',Arial,sans-serif";

  static String pestColor(PestKind kind) => switch (kind) {
    PestKind.doenca => '#E53935',
    PestKind.insetos => '#F59E0B',
    PestKind.daninhas => '#7CB342',
  };

  static String levelColor(int? level) => switch (level) {
    1 => '#20883A',
    2 => '#B45309',
    3 => '#FF3B30',
    _ => '#AEAEB2',
  };

  static String levelLabel(int? level) => switch (level) {
    1 => 'Baixo',
    2 => 'Médio',
    3 => 'Alto',
    _ => 'Sem nível',
  };

  /// NDVI em linha + ocorrências como linhas verticais na cor do pior nível
  /// do dia, com o estádio gravado no topo.
  static String timeline(FieldEvolutionSeries series) {
    const h = 200.0;
    const bottom = 28.0;
    final plotW = _w - _left - _right;
    const plotH = h - _top - bottom;
    final days = series.period.lengthDays;
    final span = days <= 1 ? 1 : days - 1;
    final ndvi = [
      for (final p in series.points)
        if (p.ndviMean != null) (p.day, p.ndviMean!),
    ];
    final minY = ndvi.fold<double>(0, (m, e) => e.$2 < m ? e.$2 : m);
    const maxY = 1.0;
    double x(DateTime day) => _left + plotW * (_offset(series, day) / span);
    double y(double v) => _top + plotH * (1 - (v - minY) / (maxY - minY));

    final out = StringBuffer(
      _open(h, 'NDVI e ocorrências de ${series.fieldName}'),
    );
    for (final v in [minY, (minY + maxY) / 2, maxY]) {
      out.write(_hLine(_left, _w - _right, y(v)));
      if (ndvi.isNotEmpty) {
        out.write(_text(_left - 6, y(v) + 3, _num(v, 1), anchor: 'end'));
      }
    }
    for (final i in _ticks(days, 4)) {
      final day = DateTime(
        series.period.start.year,
        series.period.start.month,
        series.period.start.day + i,
      );
      out.write(_text(x(day), h - 8, _shortDay(day), anchor: 'middle'));
    }
    for (final p in series.points) {
      if (!p.hasOccurrence) continue;
      final px = x(p.day);
      out.write(
        '<line x1="${_f(px)}" y1="${_f(_top)}" x2="${_f(px)}" '
        'y2="${_f(_top + plotH)}" stroke="${levelColor(_worst(p))}" '
        'stroke-width="2" stroke-dasharray="4 3"/>',
      );
      final stage = _shortStage(p.stageLabel);
      if (stage.isNotEmpty) {
        out.write(_text(px + 3, _top - 6, stage, weight: 600));
      }
    }
    if (ndvi.length > 1) {
      final points = ndvi.map((e) => '${_f(x(e.$1))},${_f(y(e.$2))}').join(' ');
      out.write(
        '<polyline points="$points" fill="none" stroke="$ndviColor" '
        'stroke-width="2"/>',
      );
    }
    for (final e in ndvi) {
      out.write(
        '<circle cx="${_f(x(e.$1))}" cy="${_f(y(e.$2))}" r="3" '
        'fill="$ndviColor"/>',
      );
    }
    out.write('</svg>');
    return out.toString();
  }

  /// Estádio observado × esperado pelo DAE. Null quando não dá para desenhar
  /// (ver [rhythmMissingReason]).
  static String? rhythm(FieldEvolutionSeries series) {
    if (rhythmMissingReason(series) != null) return null;
    final observed = [
      for (final p in series.points)
        if (p.stageOrder != null && p.dae != null) (p.dae!, p.stageOrder!),
    ];
    final expected = [
      for (final p in series.points)
        if (p.expectedStageOrder != null && p.dae != null)
          (p.dae!, p.expectedStageOrder!),
    ];
    final all = [...observed, ...expected];
    final minX = all.map((e) => e.$1).reduce((a, b) => a < b ? a : b);
    var maxX = all.map((e) => e.$1).reduce((a, b) => a > b ? a : b);
    if (maxX <= minX) maxX = minX + 1;
    final maxY = (all.map((e) => e.$2).reduce((a, b) => a > b ? a : b) + 1)
        .clamp(1, kEstadios.length - 1);
    const h = 190.0;
    const bottom = 34.0;
    final plotW = _w - _left - _right;
    const plotH = h - _top - bottom;
    double x(int dae) => _left + plotW * ((dae - minX) / (maxX - minX));
    double y(int order) => _top + plotH * (1 - order / maxY);

    final out = StringBuffer(_open(h, 'Ritmo da safra de ${series.fieldName}'));
    for (var i = 0; i <= maxY; i += 2) {
      out.write(_hLine(_left, _w - _right, y(i)));
      out.write(_text(_left - 6, y(i) + 3, kEstadios[i].code, anchor: 'end'));
    }
    final step = ((maxX - minX) / 4).ceil().clamp(1, 365);
    for (var d = minX; d <= maxX; d += step) {
      out.write(_text(x(d), h - 20, '$d', anchor: 'middle'));
    }
    out.write(
      _text(
        _left + plotW / 2,
        h - 4,
        'Dias após a emergência',
        anchor: 'middle',
      ),
    );
    if (expected.isNotEmpty) {
      final sorted = [...expected]..sort((a, b) => a.$1.compareTo(b.$1));
      final path = StringBuffer(
        'M${_f(x(sorted.first.$1))},${_f(y(sorted.first.$2))}',
      );
      for (var i = 1; i < sorted.length; i++) {
        path.write(' H${_f(x(sorted[i].$1))} V${_f(y(sorted[i].$2))}');
      }
      out.write(
        '<path d="$path" fill="none" stroke="$_expectedColor" '
        'stroke-width="1.5" stroke-dasharray="5 4"/>',
      );
    }
    final obs = [...observed]..sort((a, b) => a.$1.compareTo(b.$1));
    if (obs.length > 1) {
      out.write(
        '<polyline points="${obs.map((e) => '${_f(x(e.$1))},${_f(y(e.$2))}').join(' ')}" '
        'fill="none" stroke="$ndviColor" stroke-width="2"/>',
      );
    }
    for (final e in obs) {
      out.write(
        '<circle cx="${_f(x(e.$1))}" cy="${_f(y(e.$2))}" r="3.5" '
        'fill="$ndviColor"/>',
      );
    }
    out.write('</svg>');
    return out.toString();
  }

  /// Próximo passo quando o ritmo não pode ser desenhado; null = desenha.
  static String? rhythmMissingReason(FieldEvolutionSeries series) {
    if (!series.isSoy) return 'Ritmo da safra só para soja.';
    if (series.emergencia == null) {
      return 'Informe a emergência no talhão para ver o ritmo da safra.';
    }
    if (!series.points.any((p) => p.stageOrder != null && p.dae != null)) {
      return 'Registre o estádio nas ocorrências para ver o ritmo da safra.';
    }
    return null;
  }

  /// Barras empilhadas por tipo, uma por semana.
  static String weeklyPressure(List<EvolutionWeek> weeks) {
    const h = 200.0;
    const bottom = 28.0;
    final plotW = _w - _left - _right;
    const plotH = h - _top - bottom;
    final maxTotal = weeks.fold<int>(0, (m, w) => w.total > m ? w.total : m);
    final maxY = maxTotal < 1 ? 1 : maxTotal;
    final slot = weeks.isEmpty ? plotW : plotW / weeks.length;
    final barW = (slot * 0.55).clamp(4, 28).toDouble();
    double y(num v) => _top + plotH * (1 - v / maxY);

    final out = StringBuffer(_open(h, 'Pressão de pragas por semana'));
    final yStep = maxY <= 5 ? 1 : (maxY / 4).ceil();
    for (var v = 0; v <= maxY; v += yStep) {
      out.write(_hLine(_left, _w - _right, y(v)));
      out.write(_text(_left - 6, y(v) + 3, '$v', anchor: 'end'));
    }
    final labelEvery = weeks.length <= 6 ? 1 : (weeks.length / 6).ceil();
    for (var i = 0; i < weeks.length; i++) {
      final week = weeks[i];
      final cx = _left + slot * i + slot / 2;
      var from = 0;
      for (final kind in kPestKindOrder) {
        final value = week.counts[kind] ?? 0;
        if (value <= 0) continue;
        final top = y(from + value);
        out.write(
          '<rect x="${_f(cx - barW / 2)}" y="${_f(top)}" width="${_f(barW)}" '
          'height="${_f(y(from) - top)}" fill="${pestColor(kind)}"/>',
        );
        from += value;
      }
      if (i % labelEvery == 0) {
        out.write(
          _text(cx, h - 8, _shortDay(week.weekStart), anchor: 'middle'),
        );
      }
    }
    out.write('</svg>');
    return out.toString();
  }

  /// Linha por talhão, coluna por semana; cor = pior nível da semana.
  static String heatmap(List<(String, List<EvolutionWeek>)> rows) {
    const rowH = 22.0;
    const labelW = 150.0;
    const head = 18.0;
    final cols = rows.isEmpty ? 0 : rows.first.$2.length;
    final h = head + rows.length * rowH + 6;
    final cellW = cols == 0 ? 0.0 : (_w - labelW - _right) / cols;

    final out = StringBuffer(_open(h, 'Pior nível por talhão e semana'));
    if (cols > 0) {
      final labelEvery = cols <= 6 ? 1 : (cols / 6).ceil();
      final weeks = rows.first.$2;
      for (var c = 0; c < cols; c += labelEvery) {
        out.write(
          _text(
            labelW + cellW * c + cellW / 2,
            12,
            _shortDay(weeks[c].weekStart),
            anchor: 'middle',
          ),
        );
      }
    }
    for (var r = 0; r < rows.length; r++) {
      final (name, weeks) = rows[r];
      final top = head + r * rowH;
      out.write(_text(0, top + 15, _truncate(name, 22), color: '#1C1C1E'));
      for (var c = 0; c < weeks.length; c++) {
        final week = weeks[c];
        final color = week.total == 0
            ? _gridColor
            : levelColor(week.worstLevel);
        out.write(
          '<rect x="${_f(labelW + cellW * c + 1)}" y="${_f(top + 2)}" '
          'width="${_f(cellW - 2)}" height="${_f(rowH - 4)}" rx="3" '
          'fill="$color"/>',
        );
      }
    }
    out.write('</svg>');
    return out.toString();
  }

  /// Legenda em HTML: bolinha colorida + texto.
  static String legend(List<(String, String)> items) {
    final parts = [
      for (final (color, label) in items)
        '<span style="display:inline-flex;align-items:center;gap:4px;'
            'margin-right:12px"><span style="width:10px;height:10px;'
            'border-radius:50%;background:$color;display:inline-block">'
            '</span>${RelatorioHtmlRenderer.escapeHtml(label)}</span>',
    ];
    return '<p class="sf-caption">${parts.join()}</p>';
  }

  static String _open(double h, String label) =>
      '<svg xmlns="http://www.w3.org/2000/svg" role="img" '
      'aria-label="${RelatorioHtmlRenderer.escapeHtml(label)}" '
      'viewBox="0 0 ${_f(_w)} ${_f(h)}" width="100%" '
      'preserveAspectRatio="xMidYMid meet" style="display:block;$_font">';

  static String _hLine(double x1, double x2, double y) =>
      '<line x1="${_f(x1)}" y1="${_f(y)}" x2="${_f(x2)}" y2="${_f(y)}" '
      'stroke="$_gridColor" stroke-width="0.5"/>';

  static String _text(
    double x,
    double y,
    String text, {
    String anchor = 'start',
    int weight = 400,
    String color = _textColor,
  }) =>
      '<text x="${_f(x)}" y="${_f(y)}" font-size="10" font-weight="$weight" '
      'fill="$color" text-anchor="$anchor">'
      '${RelatorioHtmlRenderer.escapeHtml(text)}</text>';

  static int _offset(FieldEvolutionSeries series, DateTime day) =>
      DateTime.utc(day.year, day.month, day.day)
          .difference(
            DateTime.utc(
              series.period.start.year,
              series.period.start.month,
              series.period.start.day,
            ),
          )
          .inDays;

  static List<int> _ticks(int days, int count) {
    if (days <= 1) return const [0];
    final step = ((days - 1) / count).ceil().clamp(1, days);
    return [for (var i = 0; i < days; i += step) i];
  }

  static int? _worst(EvolutionPoint point) {
    if (point.pressure.isEmpty) return null;
    return point.pressure.values.reduce((a, b) => a > b ? a : b);
  }

  static String _shortStage(String? stage) {
    final value = stage?.trim() ?? '';
    if (value.isEmpty) return '';
    final cut = value.split(RegExp(r'\s+-\s+|\s')).first;
    return cut.length > 6 ? cut.substring(0, 6) : cut;
  }

  static String _shortDay(DateTime day) =>
      '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';

  static String _truncate(String value, int max) =>
      value.length <= max ? value : '${value.substring(0, max - 1)}…';

  static String _num(double v, int digits) =>
      v.toStringAsFixed(digits).replaceAll('.', ',');

  static String _f(double v) => v.toStringAsFixed(1);
}
