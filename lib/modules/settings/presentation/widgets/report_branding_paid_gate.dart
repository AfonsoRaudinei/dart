import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:soloforte_app/core/router/app_routes.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

/// Tela Meu Logo no plano gratuito (ADR-012, Adendo 3).
///
/// Logo, nome e faixa do topo nos relatórios (HTML, PDF e PPT) são do plano
/// pago. Enquanto o plano é lido, [checking] mostra a espera em vez do aviso.
class ReportBrandingPaidGate extends StatelessWidget {
  const ReportBrandingPaidGate({
    super.key,
    required this.checking,
    required this.hasSavedBranding,
  });

  final bool checking;

  /// Marca salva de um plano anterior: fica guardada e volta com o plano.
  final bool hasSavedBranding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (checking) {
      return Padding(
        key: const Key('report-branding-checking-plan'),
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Conferindo seu plano…', style: theme.textTheme.bodyMedium),
          ],
        ),
      );
    }
    return Container(
      key: const Key('report-branding-paid-gate'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.premiumSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lock_outline, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Sua marca nos relatórios',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Logo, nome e arte da faixa do topo no HTML, no PDF e no '
            'PowerPoint fazem parte dos planos pagos: Bronze, Prata e Ouro. '
            'No plano gratuito os relatórios saem com a marca SoloForte.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.premiumTextSecondary,
            ),
          ),
          if (hasSavedBranding) ...[
            const SizedBox(height: 8),
            Text(
              'Sua marca continua guardada e volta quando o plano estiver '
              'ativo.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.premiumTextSecondary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.go(AppRoutes.meuPlano),
            icon: const Icon(Icons.workspace_premium_outlined),
            label: const Text('Ver planos'),
          ),
        ],
      ),
    );
  }
}
