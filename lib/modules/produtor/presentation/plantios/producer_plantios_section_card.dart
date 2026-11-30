import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import '../../../../ui/components/premium/premium_card.dart';
import 'producer_plantios_providers.dart';

/// Cartão que abre e fecha pelo cabeçalho. A escolha vale enquanto o app
/// estiver aberto.
class ProducerPlantiosSectionCard extends ConsumerWidget {
  const ProducerPlantiosSectionCard({
    super.key,
    required this.section,
    required this.icon,
    required this.title,
    required this.child,
    this.count,
    this.countColor,
  });

  final PlantiosSection section;
  final IconData icon;
  final String title;
  final Widget child;

  /// Fica visível com o cartão fechado.
  final int? count;
  final Color? countColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expanded = ref
        .watch(plantiosExpandedSectionsProvider)
        .contains(section);
    final accent = context.themeAccent;

    return DecoratedBox(
      decoration: premiumCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              expanded: expanded,
              child: InkWell(
                key: Key('producer-plantios-section-${section.name}'),
                onTap: () {
                  final notifier = ref.read(
                    plantiosExpandedSectionsProvider.notifier,
                  );
                  notifier.state = expanded
                      ? ({...notifier.state}..remove(section))
                      : {...notifier.state, section};
                },
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, size: 20, color: accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.premiumTextPrimary,
                          ),
                        ),
                      ),
                      if (count != null) ...[
                        const SizedBox(width: 8),
                        _CountBadge(count: count!, color: countColor),
                      ],
                      const SizedBox(width: 4),
                      Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        color: context.premiumTextTertiary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: child,
              ),
          ],
        ),
      ),
    );
  }
}

/// Fundo claro com texto escuro: legível no tema claro e no escuro.
class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count, required this.color});

  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color ?? const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusSm),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFF1F2937),
        ),
      ),
    );
  }
}
