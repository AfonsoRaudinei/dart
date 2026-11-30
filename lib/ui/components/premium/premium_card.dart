import 'package:flutter/material.dart';

import '../../theme/premium/design_tokens.dart';

/// Peças visuais de cartão, no padrão dos cartões do menu.

BoxDecoration premiumCardDecoration(BuildContext context) {
  return BoxDecoration(
    color: context.premiumSurface,
    borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
    border: Border.all(color: context.premiumCardBorder),
    boxShadow: context.premiumCardShadows,
  );
}

/// Cartão com fundo e sombra. O [Material] mantém o toque visível por cima.
class PremiumCard extends StatelessWidget {
  const PremiumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: premiumCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Quadro verde claro com ícone ou sigla.
class PremiumIconSquare extends StatelessWidget {
  const PremiumIconSquare({super.key, this.icon, this.text, this.size = 40})
    : assert(icon != null || text != null);

  final IconData? icon;
  final String? text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final accent = context.themeAccent;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: icon != null
          ? Icon(icon, size: size * 0.52, color: accent)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  text!,
                  style: TextStyle(
                    fontSize: size * 0.38,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ),
    );
  }
}

/// Tela sem conteúdo: ícone, o que acontece e o próximo passo.
class PremiumEmptyCard extends StatelessWidget {
  const PremiumEmptyCard({
    super.key,
    required this.icon,
    required this.message,
    this.title,
  });

  final IconData icon;
  final String? title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PremiumIconSquare(icon: icon, size: 52),
            if (title != null) ...[
              const SizedBox(height: 12),
              Text(
                title!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: context.premiumTextPrimary,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: context.premiumTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
