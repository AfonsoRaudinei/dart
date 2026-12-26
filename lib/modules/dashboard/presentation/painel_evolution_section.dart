import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/domain/field_evolution_aggregate.dart';
import '../../../core/domain/field_evolution_series.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/user_facing_error.dart';
import '../../../ui/components/premium/premium_card.dart';
import '../../../ui/theme/premium/design_tokens.dart';
import '../analytics/painel_evolution.dart';
import '../analytics/painel_models.dart';
import '../analytics/painel_providers.dart';
import 'widgets/field_timeline_chart.dart';
import 'widgets/painel_chart_palette.dart';
import 'widgets/pressure_heatmap.dart';
import 'widgets/stage_rhythm_chart.dart';
import 'widgets/weekly_pressure_chart.dart';

/// Gráficos de evolução do cliente (ADR-084). Só lê; não grava nada.
class PainelEvolutionSection extends ConsumerWidget {
  const PainelEvolutionSection({super.key, required this.clientId});

  final String clientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(painelEvolutionVisibleProvider);
    final toggle = _EvolutionVisibilityToggle(
      visible: visible,
      onChanged: (value) =>
          ref.read(painelEvolutionVisibleProvider.notifier).state = value,
    );
    if (!visible) {
      return Padding(padding: const EdgeInsets.only(bottom: 12), child: toggle);
    }

    final option = ref.watch(painelPeriodProvider);
    final async = ref.watch(
      painelEvolutionProvider((clientId: clientId, option: option)),
    );
    final data = async.valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 12), child: toggle),
        _Card(
          cardKey: const Key('painel_evolucao'),
          title: 'Evolução da lavoura',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PeriodPicker(
                selected: data?.option ?? option,
                safraAvailable: data?.safraAvailable ?? false,
                onChanged: (value) =>
                    ref.read(painelPeriodProvider.notifier).state = value,
              ),
              const SizedBox(height: 8),
              async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => _Message(
                  userFacingError(
                    error,
                    action: 'Não deu para montar a evolução',
                  ),
                  isError: true,
                ),
                data: (evolution) => _Overview(evolution: evolution),
              ),
            ],
          ),
        ),
        if (data != null && data.series.isNotEmpty)
          _Card(
            cardKey: const Key('painel_evolucao_talhoes'),
            title: 'Evolução por talhão',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final series in data.series)
                  _FieldBlock(
                    series: series,
                    focus: data.focusByField[series.fieldId],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Liga e desliga os gráficos de evolução (ADR-084). Ligado por padrão.
class _EvolutionVisibilityToggle extends StatelessWidget {
  const _EvolutionVisibilityToggle({
    required this.visible,
    required this.onChanged,
  });

  final bool visible;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      child: Row(
        children: [
          Expanded(
            child: Text(
              visible ? 'Gráficos de evolução' : 'Gráficos de evolução ocultos',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.premiumTextPrimary,
              ),
            ),
          ),
          Switch.adaptive(
            key: const Key('painel_evolucao_visivel'),
            value: visible,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({
    required this.selected,
    required this.safraAvailable,
    required this.onChanged,
  });

  final PainelPeriodOption selected;
  final bool safraAvailable;
  final ValueChanged<PainelPeriodOption> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final option in PainelPeriodOption.values)
          ChoiceChip(
            key: Key('painel_periodo_${option.name}'),
            label: Text(option.label),
            selected: option == selected,
            onSelected: option == PainelPeriodOption.safra && !safraAvailable
                ? null
                : (_) => onChanged(option),
          ),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.evolution});

  final PainelEvolution evolution;

  @override
  Widget build(BuildContext context) {
    final period = evolution.period;
    final children = <Widget>[
      Text(
        '${painelShortDay(period.start)} a ${painelShortDay(period.end)} · '
        'comparado aos ${period.lengthDays} dias anteriores.',
        style: TextStyle(fontSize: 13, color: context.premiumTextSecondary),
      ),
      if (!evolution.safraAvailable)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Para ver a safra inteira, informe o plantio no talhão.',
            style: TextStyle(fontSize: 12, color: context.premiumTextSecondary),
          ),
        ),
      const SizedBox(height: 10),
    ];

    final error = evolution.occurrenceError ?? evolution.fieldError;
    if (error != null) {
      children.add(
        _Message(
          userFacingError(
            error,
            action: evolution.occurrenceError != null
                ? 'Não deu para ler as ocorrências'
                : 'Não deu para ler os talhões',
          ),
          isError: true,
        ),
      );
      children.add(const SizedBox(height: 8));
    }

    if (evolution.series.isEmpty) {
      children.add(
        const _Message(
          'Nenhuma ocorrência nem imagem NDVI nos talhões deste período.',
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      );
    }

    final perField = [
      for (final series in evolution.series) (series, weeklyPressure(series)),
    ];
    final merged = mergeEvolutionWeeks([for (final (_, w) in perField) w]);
    final hasPest = merged.any((week) => week.total > 0);

    children.addAll([
      const _Subtitle('Pressão de pragas por semana'),
      if (hasPest) ...[
        WeeklyPressureChart(weeks: merged),
        const SizedBox(height: 8),
        PressureTrendRow(
          current: evolution.currentTotals,
          previous: evolution.previousTotals,
        ),
      ] else
        const _Message('Nenhuma praga, doença ou daninha neste período.'),
      const SizedBox(height: 14),
      const _Subtitle('Pior nível por talhão e semana'),
      if (hasPest)
        PressureHeatmap(
          rows: [
            for (final (series, weeks) in perField)
              if (weeks.any((w) => w.total > 0)) (series.fieldName, weeks),
          ],
        )
      else
        const _Message('Sem ocorrência de praga para comparar talhões.'),
    ]);
    if (evolution.ndviUnavailable) {
      children.add(
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: _Message(
            'O histórico NDVI do aparelho não pôde ser lido agora.',
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _FieldBlock extends StatelessWidget {
  const _FieldBlock({required this.series, this.focus});

  final FieldEvolutionSeries series;
  final FieldFocus? focus;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (series.farmName != null) series.farmName!,
      if (series.crop != null && series.crop!.trim().isNotEmpty)
        series.crop!.trim(),
      if (series.emergencia != null)
        'emergência ${painelShortDay(series.emergencia!)}',
    ].join(' · ');
    final pins = series.pins.length;
    return Padding(
      key: Key('painel_talhao_${series.fieldId}'),
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      series.fieldName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.premiumTextPrimary,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.premiumTextSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (focus != null)
                TextButton(
                  onPressed: () => context.go(_focusUri(focus!)),
                  child: const Text('Ver no mapa'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          FieldTimelineChart(series: series),
          if (pins > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                pins == 1
                    ? '1 ponto acompanhado em mais de uma visita.'
                    : '$pins pontos acompanhados em mais de uma visita.',
                style: TextStyle(
                  fontSize: 12,
                  color: context.premiumTextSecondary,
                ),
              ),
            ),
          const SizedBox(height: 10),
          const _Subtitle('Ritmo da safra'),
          StageRhythmChart(series: series),
        ],
      ),
    );
  }
}

String _focusUri(FieldFocus focus) {
  return '${AppRoutes.map}?modo=foco&lat=${focus.lat.toStringAsFixed(6)}'
      '&lng=${focus.lng.toStringAsFixed(6)}';
}

class _Card extends StatelessWidget {
  const _Card({
    required this.cardKey,
    required this.title,
    required this.child,
  });

  final Key cardKey;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: cardKey,
      padding: const EdgeInsets.only(bottom: 12),
      child: PremiumCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: context.premiumTextPrimary,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: context.premiumTextPrimary,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.isError = false});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 1.35,
        color: isError
            ? Theme.of(context).colorScheme.error
            : context.premiumTextSecondary,
      ),
    );
  }
}
