part of 'occurrence_detail_sheet.dart';

class _DetailRowData {
  final String label;
  final String? value;
  final WidgetBuilder? valueBuilder;
  final bool selectable;

  const _DetailRowData({
    required this.label,
    this.value,
    this.valueBuilder,
    this.selectable = false,
  });
}

/// Título do card de dados, com Editar ao lado das informações.
class _DataCardHeader extends StatelessWidget {
  const _DataCardHeader({required this.onEdit});

  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Dados',
              style: TextStyle(
                color: v.titleColor,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (onEdit != null)
            TextButton(
              key: const ValueKey('data_card_edit'),
              onPressed: onEdit,
              child: Text('Editar', style: TextStyle(color: v.iconStroke)),
            ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  final String label;
  final Color color;

  const _HeaderChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final bool isDark;
  final bool isIos;
  final String label;
  final String? value;
  final WidgetBuilder? valueBuilder;
  final bool showDivider;
  final bool selectable;

  const _DetailRow({
    required this.isDark,
    this.isIos = false,
    required this.label,
    this.value,
    this.valueBuilder,
    required this.showDivider,
    this.selectable = false,
  });

  static TextStyle valueStyle(
    BuildContext context,
    bool isDark, {
    bool isIos = false,
  }) {
    final v = SoloForteSheetVisuals.of(context);
    return TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      letterSpacing: -0.4,
      color: isIos
          ? v.titleColor
          : (isDark
                ? PremiumTokens.textPrimaryDark
                : PremiumTokens.textPrimaryLight),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final labelColor = isIos
        ? v.subtitleColor
        : (isDark ? const Color(0xFF8E8E93) : const Color(0xFF6C6C70));
    final dividerColor = isIos
        ? v.rowDivider
        : (isDark ? PremiumTokens.hairlineDark : context.premiumHairline);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.07,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (valueBuilder != null)
                      valueBuilder!(context)
                    else if (selectable)
                      SelectableText(
                        value ?? '—',
                        style: valueStyle(context, isDark, isIos: isIos),
                      )
                    else
                      Text(
                        value ?? '—',
                        style: valueStyle(context, isDark, isIos: isIos),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Divider(
              thickness: PremiumTokens.hairlineThickness,
              color: dividerColor,
              height: 1,
            ),
          ),
      ],
    );
  }
}
