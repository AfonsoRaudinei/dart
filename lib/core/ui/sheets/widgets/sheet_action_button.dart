import 'package:flutter/cupertino.dart';

import '../solo_forte_sheet_visuals.dart';

enum SheetActionRole { primary, secondary, destructive }

/// Botão de ação dos sheets no padrão iOS: largura inteira e 50 pt.
///
/// `primary` é cheio na cor do tema, `secondary` usa um fundo claro da mesma
/// cor e `destructive` um fundo vermelho claro.
class SheetActionButton extends StatelessWidget {
  const SheetActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.role = SheetActionRole.primary,
    this.icon,
  });

  final String label;

  /// `null` desabilita o botão.
  final VoidCallback? onPressed;
  final SheetActionRole role;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final red = CupertinoColors.systemRed.resolveFrom(context);
    final (background, foreground) = onPressed == null
        ? (v.subtitleColor.withValues(alpha: 0.16), v.subtitleColor)
        : switch (role) {
            SheetActionRole.primary => (v.accent, v.ctaText),
            SheetActionRole.secondary => (
              v.accent.withValues(alpha: 0.12),
              v.accent,
            ),
            SheetActionRole.destructive => (red.withValues(alpha: 0.12), red),
          };

    return SizedBox(
      width: double.infinity,
      child: CupertinoButton(
        onPressed: onPressed,
        color: background,
        disabledColor: background,
        minimumSize: const Size.fromHeight(50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        borderRadius: BorderRadius.circular(v.ctaRadius),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: foreground,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
