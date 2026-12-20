import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/components/premium/premium_card.dart';
import 'package:soloforte_app/ui/components/premium/premium_motion.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

import '../../domain/entities/feedback_stats.dart';
import '../../domain/entities/feedback_type.dart';
import 'feedback_visuals.dart';

/// Resumo do que já foi enviado. É secundário: fica abaixo da ação principal.
class FeedbackHistoryCard extends StatelessWidget {
  final FeedbackStats stats;
  final VoidCallback onRetry;

  const FeedbackHistoryCard({
    super.key,
    required this.stats,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Seus feedbacks',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.premiumTextPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (stats.isUnavailable)
            _buildUnavailable(context)
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final type in FeedbackType.values)
                  Expanded(child: _buildCount(context, type)),
              ],
            ),
            ..._buildModules(context),
          ],
        ],
      ),
    );
  }

  Widget _buildUnavailable(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Não foi possível carregar agora. Você pode enviar normalmente.',
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: context.premiumTextSecondary,
            ),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('Tentar de novo')),
      ],
    );
  }

  Widget _buildCount(BuildContext context, FeedbackType type) {
    final count = switch (type) {
      FeedbackType.bug => stats.bugCount,
      FeedbackType.suggestion => stats.suggestionCount,
      FeedbackType.praise => stats.praiseCount,
    };
    return MergeSemantics(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(type.icon, size: 18, color: type.color(context)),
              const SizedBox(width: 6),
              AnimatedCount(
                value: count,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: context.premiumTextPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            type.label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.premiumTextSecondary),
          ),
        ],
      ),
    );
  }

  /// Barras só aparecem quando há o que comparar (dois módulos ou mais).
  List<Widget> _buildModules(BuildContext context) {
    final entries =
        stats.suggestionsByModule.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    if (entries.length < 2) return const [];
    final max = entries.first.value;
    final reduce = MediaQuery.disableAnimationsOf(context);

    return [
      const SizedBox(height: 16),
      Divider(height: 1, color: context.premiumCardBorder),
      const SizedBox(height: 14),
      Text(
        'Suas sugestões por área',
        style: TextStyle(fontSize: 13, color: context.premiumTextSecondary),
      ),
      for (final entry in entries.take(3))
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: MergeSemantics(
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    entry.key.shortLabel,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                ),
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: entry.value / max),
                    duration: reduce ? Duration.zero : kPremiumCountDuration,
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        color: context.themeAccent,
                        backgroundColor: context.themeAccent.withValues(
                          alpha: 0.1,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${entry.value}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.premiumTextPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}
