import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/layout_constants.dart';
import '../../../core/router/app_routes.dart';
import '../../../ui/components/premium/premium_page_title.dart';
import '../../../ui/theme/premium/design_tokens.dart';

/// Aviso ao abrir `/painel` sem query: o Painel ainda está em desenvolvimento.
class PainelIntro extends StatelessWidget {
  const PainelIntro({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, kFabSafeArea),
          children: [
            const PremiumPageTitle(
              'Resumo da lavoura',
              padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
            ),
            Text(
              'O Resumo da lavoura ainda está em desenvolvimento.',
              style: TextStyle(
                fontSize: 16,
                height: 1.35,
                color: context.premiumTextPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Você já pode usar o que está pronto. Se tiver uma ideia para melhorar, mande no Feedback.',
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: context.premiumTextSecondary,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: () => context.push('${AppRoutes.painel}?lista=1'),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Abrir o resumo'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                onPressed: () => context.push(AppRoutes.feedback),
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.primary,
                  side: BorderSide(color: scheme.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Enviar uma ideia'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
