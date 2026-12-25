part of 'relatorios_page.dart';

// ── Labels de ocorrência (sem snake_case) ────────────────────────────────────

String _occurrenceCategoryLabel(String? category) {
  return OccurrenceCategory.fromString(category).label;
}

String _occurrenceUrgencyLabel(String? type) {
  switch ((type ?? '').toLowerCase()) {
    case 'alta':
      return 'Alta';
    case 'baixa':
      return 'Baixa';
    case 'média':
    case 'media':
      return 'Média';
    default:
      if (type == null || type.trim().isEmpty) return 'Média';
      // Já legível (ex.: "Média") ou legado
      if (!type.contains('_')) return type;
      return _occurrenceCategoryLabel(type);
  }
}

String _occurrenceCardTitle(Occurrence occurrence) {
  final category = occurrence.category;
  if (category != null && category.trim().isNotEmpty) {
    return _occurrenceCategoryLabel(category);
  }
  // type pode ser urgência OU categoria legada
  final asCategory = OccurrenceCategory.fromString(occurrence.type);
  if (occurrence.type.contains('_') ||
      asCategory != OccurrenceCategory.doenca ||
      occurrence.type.toLowerCase() == 'doenca' ||
      occurrence.type.toLowerCase() == 'doença') {
    return asCategory.label;
  }
  return _occurrenceUrgencyLabel(occurrence.type);
}

String? _occurrenceCardSubtitle(Occurrence occurrence, {String? clientName}) {
  final name = clientName?.trim() ?? '';
  final urgency = _occurrenceUrgencyLabel(occurrence.type);
  final category = occurrence.category;
  final urgencyLine = category != null && category.trim().isNotEmpty
      ? 'Urgência: $urgency'
      : null;
  final parts = [
    if (name.isNotEmpty) name,
    if (urgencyLine != null) urgencyLine,
  ];
  if (parts.isEmpty) return null;
  return parts.join(' · ');
}

/// Trilho de urgência: gradiente verde → âmbar → vermelho, preenchido até o
/// nível (Baixa 1/3 · Média 2/3 · Alta inteiro), com um ponto na ponta.
class _UrgencyBar extends StatelessWidget {
  final String urgency;

  const _UrgencyBar({required this.urgency});

  static const double _width = 72;
  static const double _height = 4;
  static const double _dot = 10;
  static const _gradient = LinearGradient(
    colors: [Color(0xFF2E9E4F), Color(0xFFF2B600), Color(0xFFD93025)],
  );

  @override
  Widget build(BuildContext context) {
    final fraction = switch (urgency.toLowerCase()) {
      'alta' => 1.0,
      'média' || 'media' => 2 / 3,
      _ => 1 / 3,
    };
    return SizedBox(
      key: const Key('relatorios_urgency_bar'),
      width: _width,
      height: _dot,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fraction),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          final edge = _width * value;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              // Trilho completo, em cinza neutro (não sugere urgência maior).
              Container(
                width: _width,
                height: _height,
                decoration: BoxDecoration(
                  color: const Color(0x338E8E93),
                  borderRadius: BorderRadius.circular(_height / 2),
                ),
              ),
              // Parte preenchida: mesmo gradiente do trilho, recortado.
              ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: value,
                  child: _track(_width),
                ),
              ),
              Positioned(
                left: (edge - _dot / 2).clamp(0.0, _width - _dot),
                child: Container(
                  width: _dot,
                  height: _dot,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0x33000000),
                      width: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _track(double width) => Container(
    width: width,
    height: _height,
    decoration: BoxDecoration(
      gradient: _gradient,
      borderRadius: BorderRadius.circular(_height / 2),
    ),
  );
}

// ── Menu assíncrono ──────────────────────────────────────────────────────────

class _AsyncActionMenu extends StatefulWidget {
  final String tooltip;
  final List<PopupMenuEntry<String>> Function(BuildContext context) itemBuilder;
  final Future<void> Function(String value) onSelected;

  const _AsyncActionMenu({
    required this.tooltip,
    required this.itemBuilder,
    required this.onSelected,
  });

  @override
  State<_AsyncActionMenu> createState() => _AsyncActionMenuState();
}

class _AsyncActionMenuState extends State<_AsyncActionMenu> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    if (_busy) {
      return const SizedBox.square(
        dimension: 40,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return PopupMenuButton<String>(
      tooltip: widget.tooltip,
      itemBuilder: widget.itemBuilder,
      onSelected: _run,
    );
  }

  Future<void> _run(String value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onSelected(value);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userFacingError(e, action: 'Erro na ação'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

// ── Segmented header ─────────────────────────────────────────────────────────

enum _RelatoriosSegment { visitas, ocorrencias, gerados, consolidados, midia }

class _RelatoriosSegmentBar extends StatelessWidget {
  final _RelatoriosSegment selected;
  final ValueChanged<_RelatoriosSegment> onSelected;
  final bool hideVisitas;

  const _RelatoriosSegmentBar({
    required this.selected,
    required this.onSelected,
    this.hideVisitas = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.isPremiumDark
            ? const Color(0xFF1C1C1E)
            : const Color(0xFFE5E5EA),
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 4 visíveis: scroll horizontal quando a largura não comporta labels.
          final useScroll = constraints.maxWidth < 420;
          final segments = <Widget>[
            if (!hideVisitas)
              _seg(context, 'Visitas', _RelatoriosSegment.visitas, useScroll),
            _seg(
              context,
              'Ocorrências',
              _RelatoriosSegment.ocorrencias,
              useScroll,
            ),
            _seg(context, 'Marketing', _RelatoriosSegment.gerados, useScroll),
            _seg(
              context,
              'Consolidados',
              _RelatoriosSegment.consolidados,
              useScroll,
            ),
            // OCULTO — 17/08/2026
            // Aba Mídia suspensa temporariamente. Fotos agora pertencem a cases
            // de marketing. Reativar quando o relatório HTML de marketing estiver pronto.
            // _seg(context, 'Mídia', _RelatoriosSegment.midia, useScroll),
          ];
          if (useScroll) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: segments),
            );
          }
          return Row(children: segments);
        },
      ),
    );
  }

  Widget _seg(
    BuildContext context,
    String label,
    _RelatoriosSegment value,
    bool scrollable,
  ) {
    final isSelected = selected == value;
    final child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelected(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        padding: scrollable
            ? const EdgeInsets.symmetric(horizontal: 12)
            : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: isSelected
              ? (context.isPremiumDark ? const Color(0xFF3A3A3C) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: -0.2,
            color: isSelected
                ? context.premiumTextPrimary
                : context.premiumTextSecondary,
          ),
        ),
      ),
    );
    if (scrollable) {
      return SizedBox(height: 34, child: child);
    }
    return Expanded(child: child);
  }
}

// ── Empty / loading / error ──────────────────────────────────────────────────

class _PremiumEmptyState extends StatelessWidget {
  final String message;
  final String? ctaLabel;
  final VoidCallback? onCta;

  const _PremiumEmptyState({required this.message, this.ctaLabel, this.onCta});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              color: context.premiumTextSecondary,
            ),
          ),
          if (ctaLabel != null && onCta != null) ...[
            const SizedBox(height: 14),
            TextButton(
              onPressed: onCta,
              child: Text(
                ctaLabel!,
                style: TextStyle(
                  color: context.themeAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionLoading extends StatelessWidget {
  final String title;
  const _SectionLoading({required this.title});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: context.premiumTextPrimary,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ],
    );
  }
}

class _SectionError extends StatelessWidget {
  final String title;
  final VoidCallback onRetry;
  const _SectionError({required this.title, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: context.premiumTextPrimary,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Erro ao carregar dados',
                  style: TextStyle(
                    fontSize: 13,
                    color: PremiumTokens.alertError,
                  ),
                ),
              ),
              TextButton(
                onPressed: onRetry,
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Card Premium (inset grouped) ─────────────────────────────────────────────

class _DataCard extends StatelessWidget {
  final Widget? leading;
  final String? eyebrow;
  final String title;
  final String? subtitle;
  final String date;
  final String statusLabel;
  final Color statusColor;
  final Widget? trailing;
  final Widget? bar;
  final VoidCallback? onTap;

  const _DataCard({
    this.leading,
    this.eyebrow,
    required this.title,
    this.subtitle,
    required this.date,
    required this.statusLabel,
    required this.statusColor,
    this.trailing,
    this.bar,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: context.premiumSurface,
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
        boxShadow: PremiumTokens.premiumShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 12),
              child: leading!,
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow?.isNotEmpty == true) ...[
                  Text(
                    eyebrow!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      color: context.premiumTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: context.premiumTextPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.premiumTextSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (bar != null) ...[const SizedBox(height: 8), bar!],
                // Data e selo vazios somem: o cartão não mostra texto sem função.
                if (date.isNotEmpty || statusLabel.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        date,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: context.premiumTextSecondary.withValues(
                            alpha: 0.85,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (statusLabel.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 2), trailing!],
        ],
      ),
    );

    if (onTap == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: content,
    );
  }
}

/// Card com tap assíncrono — spinner no trailing enquanto aguarda (ex.: build HTML).
class _AsyncDataCard extends StatefulWidget {
  final Widget? leading;
  final String? eyebrow;
  final String title;
  final String? subtitle;
  final String date;
  final String statusLabel;
  final Color statusColor;
  final Widget? bar;
  final Widget? trailing;
  final Future<void> Function()? onTapAsync;

  const _AsyncDataCard({
    this.leading,
    this.eyebrow,
    required this.title,
    this.subtitle,
    required this.date,
    required this.statusLabel,
    required this.statusColor,
    this.bar,
    this.trailing,
    this.onTapAsync,
  });

  @override
  State<_AsyncDataCard> createState() => _AsyncDataCardState();
}

class _AsyncDataCardState extends State<_AsyncDataCard> {
  bool _busy = false;

  Future<void> _handleTap() async {
    if (_busy || widget.onTapAsync == null) return;
    setState(() => _busy = true);
    try {
      await widget.onTapAsync!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _DataCard(
      leading: widget.leading,
      eyebrow: widget.eyebrow,
      title: widget.title,
      subtitle: widget.subtitle,
      date: widget.date,
      statusLabel: widget.statusLabel,
      statusColor: widget.statusColor,
      bar: widget.bar,
      trailing: _busy
          ? const SizedBox.square(
              dimension: 40,
              child: Center(
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : widget.trailing,
      onTap: widget.onTapAsync == null || _busy ? null : _handleTap,
    );
  }
}

class _InsetGroupHeader extends StatelessWidget {
  final String title;
  final int count;

  const _InsetGroupHeader({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
              color: context.premiumTextSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: const Color(0xFFE5E5EA),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: context.premiumTextSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opção de um filtro em menu ([_RelatoriosFilterPill]).
class _RelatoriosFilterOption<T> {
  final T value;
  final String label;

  const _RelatoriosFilterOption(this.value, this.label);
}

/// Linha única de filtros (iOS premium): pílulas que abrem um menu em sheet,
/// no lugar de fileiras de chips que ocupavam a tela. Rola na horizontal se
/// faltar largura; "Limpar" aparece só quando há filtro ativo.
class _RelatoriosFilterBar extends StatelessWidget {
  final List<Widget> pills;
  final VoidCallback? onClear;

  const _RelatoriosFilterBar({required this.pills, this.onClear});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final pill in pills) ...[pill, const SizedBox(width: 8)],
          if (onClear != null)
            TextButton(
              key: const Key('relatorios_filter_clear'),
              onPressed: onClear,
              style: TextButton.styleFrom(
                foregroundColor: context.themeAccent,
                minimumSize: const Size(44, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Limpar',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pílula de filtro: mostra o título (ex.: "Status") e, com filtro ativo, o
/// valor escolhido em destaque. Toque abre lista com marca de seleção.
class _RelatoriosFilterPill<T> extends StatelessWidget {
  final String title;
  final List<_RelatoriosFilterOption<T>> options;
  final T value;
  final T defaultValue;
  final ValueChanged<T> onChanged;

  const _RelatoriosFilterPill({
    super.key,
    required this.title,
    required this.options,
    required this.value,
    required this.defaultValue,
    required this.onChanged,
  });

  Future<void> _open(BuildContext context) async {
    final v = SoloForteSheetVisuals.of(context);
    final picked = await showSoloForteSheet<T>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          // Respiro extra embaixo: o FAB global não pode cobrir a última opção.
          padding: const EdgeInsets.fromLTRB(20, 4, 20, kFabSafeArea),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: v.titleColor,
                  fontSize: v.titleFontSize,
                  fontWeight: v.titleWeight,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, thickness: 0.5, color: v.dividerColor),
                InkWell(
                  key: Key('relatorios_filter_option_$i'),
                  onTap: () => Navigator.of(sheetContext).pop(options[i].value),
                  child: SizedBox(
                    height: 52,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            options[i].label,
                            style: TextStyle(
                              // Seleção só em texto: cor de destaque + peso.
                              color: options[i].value == value
                                  ? v.accent
                                  : v.titleColor,
                              fontSize: 16,
                              fontWeight: options[i].value == value
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (picked != null && picked != value) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final active = value != defaultValue;
    final accent = context.themeAccent;
    final label = active
        ? options.firstWhere((o) => o.value == value).label
        : title;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 34,
        padding: const EdgeInsets.only(left: 14, right: 8),
        decoration: BoxDecoration(
          color: active
              ? accent.withValues(alpha: 0.10)
              : context.premiumSurface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.45)
                : context.premiumHairline,
            width: 0.6,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? accent : context.premiumTextPrimary,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              // icone-acao: indica que a pílula abre o menu do filtro
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: active ? accent : context.premiumTextSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
