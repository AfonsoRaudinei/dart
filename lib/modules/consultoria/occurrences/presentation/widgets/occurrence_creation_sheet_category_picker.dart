part of 'occurrence_creation_sheet.dart';

/// Grade 4×2 de categorias. Cada ícone usa a cor do pino no mapa.
class _CategoryPicker extends StatefulWidget {
  final String? selectedValue;
  final ValueChanged<_OccurrenceCategory> onSelected;

  const _CategoryPicker({
    required this.selectedValue,
    required this.onSelected,
  });

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker>
    with AutomaticKeepAliveClientMixin {
  static const _columns = 4;

  // Sem isto a lista descarta a grade ao rolar e a entrada animaria de novo.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        for (var start = 0; start < _categories.length; start += _columns) ...[
          if (start > 0) const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = start; i < start + _columns; i++)
                Expanded(
                  child: i < _categories.length
                      ? PremiumEntrance(
                          index: i,
                          child: _CategoryTile(
                            category: _categories[i],
                            isSelected:
                                widget.selectedValue == _categories[i].value,
                            onTap: () => widget.onSelected(_categories[i]),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final _OccurrenceCategory category;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final color = category.enumValue?.markerColor ?? v.iconStroke;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: PressableScale(
          pressedScale: 0.92,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: isSelected ? 1.08 : 1,
                  duration: duration,
                  curve: Curves.easeOutBack,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? color
                          : Color.alphaBlend(
                              color.withValues(alpha: 0.12),
                              v.sheetBackground,
                            ),
                      border: Border.all(
                        color: color.withValues(alpha: isSelected ? 1 : 0.2),
                      ),
                      boxShadow: isSelected && !v.isDark
                          ? [
                              BoxShadow(
                                color: color.withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 5),
                              ),
                            ]
                          : v.cardShadows,
                    ),
                    child: Center(
                      child: OccurrenceCategoryIcon(
                        category: category.value,
                        size: 25,
                        color: isSelected ? Colors.white : color,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  category.label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: v.onSheetPrimary,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
