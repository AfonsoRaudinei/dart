import 'package:flutter/material.dart';

import '../../theme/premium/design_tokens.dart';

/// Abas no mesmo desenho das abas da Agenda: trilha cinza e a
/// escolhida em destaque, sem contorno nem preenchimento verde.
class PremiumSegmentedBar<T> extends StatelessWidget {
  const PremiumSegmentedBar({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<({T value, String label})> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isPremiumDark;

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF242426) : const Color(0xFFE5E5EA),
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final segment in segments)
            Expanded(child: _item(context, segment, isDark)),
        ],
      ),
    );
  }

  Widget _item(
    BuildContext context,
    ({T value, String label}) segment,
    bool isDark,
  ) {
    final isSelected = segment.value == selected;

    return Semantics(
      button: true,
      selected: isSelected,
      inMutuallyExclusiveGroup: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isSelected ? null : () => onChanged(segment.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.all(4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? context.premiumSurface : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
            border: isSelected
                ? Border.all(color: context.themeAccent.withValues(alpha: 0.35))
                : null,
            boxShadow: isSelected && !isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            segment.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              color: isSelected
                  ? context.premiumTextPrimary
                  : context.premiumTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
