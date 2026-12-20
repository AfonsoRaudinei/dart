import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/components/premium/premium_motion.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

class FeedbackSuccessView extends StatelessWidget {
  final VoidCallback onBackToMap;
  final VoidCallback onSendAnother;

  const FeedbackSuccessView({
    super.key,
    required this.onBackToMap,
    required this.onSendAnother,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.themeAccent;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: reduce ? 1 : 0.4, end: 1),
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 500),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.3),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 52,
                ),
              ),
            ),
            const SizedBox(height: 28),
            PremiumEntrance(
              index: 2,
              child: Column(
                children: [
                  Text(
                    'Obrigado!',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Recebemos seu feedback. Ele ajuda a deixar o SoloForte melhor para você.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      color: context.premiumTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: onBackToMap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      PremiumTokens.borderRadiusMd,
                    ),
                  ),
                ),
                child: const Text('Voltar ao Mapa'),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onSendAnother,
              child: const Text('Enviar outro feedback'),
            ),
          ],
        ),
      ),
    );
  }
}
