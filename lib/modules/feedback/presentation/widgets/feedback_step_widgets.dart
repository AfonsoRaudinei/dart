import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/components/premium/premium_card.dart';
import 'package:soloforte_app/ui/components/premium/premium_motion.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

const _stepDuration = Duration(milliseconds: 250);

/// Entrada suave (fade + leve subida), em cascata conforme [index].
class FeedbackEntrance extends StatelessWidget {
  final int index;
  final Widget child;

  const FeedbackEntrance({super.key, this.index = 0, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delayMs = index * 45;
    final totalMs = _stepDuration.inMilliseconds + delayMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(delayMs / totalMs, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Barra segmentada: mostra onde o usuário está e quanto falta.
class FeedbackProgress extends StatelessWidget {
  final int current;
  final int total;

  const FeedbackProgress({
    super.key,
    required this.current,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 5,
                child: ColoredBox(
                  color: context.premiumTextPrimary.withValues(alpha: 0.1),
                  child: AnimatedFractionallySizedBox(
                    duration: reduce ? Duration.zero : _stepDuration,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerLeft,
                    widthFactor: i <= current ? 1 : 0,
                    child: ColoredBox(color: context.themeAccent),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        const SizedBox(width: 6),
        Text(
          'Passo $current de $total',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.premiumTextSecondary,
          ),
        ),
      ],
    );
  }
}

/// Opção tocável: cartão flutuante que afunda ao toque.
///
/// Com [description] vira uma linha completa; sem, um bloco compacto de grade.
class FeedbackOption extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? description;
  final bool isSelected;
  final VoidCallback onTap;

  const FeedbackOption({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.description,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final compact = description == null;
    final radius = BorderRadius.circular(PremiumTokens.borderRadiusMd);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        child: PressableScale(
          child: DecoratedBox(
            decoration: premiumCardDecoration(context).copyWith(
              border: Border.all(
                color: isSelected ? color : context.premiumCardBorder,
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: compact ? 56 : 76),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 10 : 14,
                      vertical: compact ? 8 : 12,
                    ),
                    child: Row(
                      children: [
                        FeedbackIconBadge(
                          icon: icon,
                          color: color,
                          size: compact ? 34 : 46,
                        ),
                        SizedBox(width: compact ? 10 : 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontSize: compact ? 14 : 16,
                                  height: 1.2,
                                  fontWeight: FontWeight.w600,
                                  color: context.premiumTextPrimary,
                                ),
                              ),
                              if (description != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  description!,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.3,
                                    color: context.premiumTextSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!compact)
                          Icon(
                            isSelected
                                ? Icons.check_circle
                                : Icons.chevron_right,
                            size: 22,
                            color: isSelected
                                ? color
                                : context.premiumTextTertiary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ícone sobre um degradê suave da própria cor: dá volume sem pesar.
class FeedbackIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const FeedbackIconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0.08),
            color.withValues(alpha: 0.22),
          ],
        ),
      ),
      child: Icon(icon, size: size * 0.54, color: color),
    );
  }
}

/// Resposta já dada, recolhida em uma linha. Toque para alterar.
class FeedbackAnswerRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String question;
  final String answer;
  final VoidCallback? onEdit;

  const FeedbackAnswerRow({
    super.key,
    required this.icon,
    required this.color,
    required this.question,
    required this.answer,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: PressableScale(
          child: PremiumCard(
            padding: EdgeInsets.zero,
            child: InkWell(
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    FeedbackIconBadge(icon: icon, color: color, size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            question,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.premiumTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            answer,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: context.premiumTextPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Alterar',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.themeAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
