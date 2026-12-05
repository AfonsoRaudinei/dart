import 'package:flutter/cupertino.dart';

import '../../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';

/// Grupo de ações da ficha no formato de lista agrupada do iOS.
class OccurrenceActionGroup extends StatelessWidget {
  const OccurrenceActionGroup({
    super.key,
    required this.children,
    required this.color,
    required this.radius,
  });

  final List<Widget> children;

  /// Mesma cor e raio do cartão de dados da ficha.
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          border: v.isIos ? Border.all(color: v.cardBorder) : null,
        ),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const OccurrenceActionDivider(),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class OccurrenceActionDivider extends StatelessWidget {
  const OccurrenceActionDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 0.5,
    margin: const EdgeInsets.only(left: 48),
    color: SoloForteSheetVisuals.of(context).dividerColor,
  );
}

/// Linha de ação. [destructive] centraliza o texto em vermelho, sem ícone.
class OccurrenceActionRow extends StatelessWidget {
  const OccurrenceActionRow({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.chevron = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool chevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final text = Text(
      label,
      textAlign: destructive ? TextAlign.center : TextAlign.start,
      style: TextStyle(
        fontSize: 17,
        letterSpacing: -0.4,
        color: destructive
            ? CupertinoColors.systemRed.resolveFrom(context)
            : v.titleColor,
      ),
    );

    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      onPressed: onTap,
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: v.iconStroke),
            const SizedBox(width: 12),
          ],
          Expanded(child: text),
          if (chevron)
            Icon(
              CupertinoIcons.chevron_forward,
              size: 16,
              color: v.subtitleColor,
            ),
        ],
      ),
    );
  }
}
