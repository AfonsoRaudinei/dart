import 'package:flutter/material.dart';

import '../../../../core/domain/occurrence_pressure.dart';
import '../../../../ui/theme/premium/design_tokens.dart';

/// Cores dos gráficos do Resumo. Tipos de praga com as mesmas cores dos pinos
/// do mapa; níveis com os alertas do Design System. Não altera o tema.
Color painelPestColor(PestKind kind) => switch (kind) {
  PestKind.doenca => const Color(0xFFE53935),
  PestKind.insetos => const Color(0xFFF59E0B),
  PestKind.daninhas => const Color(0xFF7CB342),
};

Color painelLevelColor(BuildContext context, int? level) => switch (level) {
  1 => PremiumTokens.brandGreenAccessible,
  2 => context.premiumWarning,
  3 => PremiumTokens.alertError,
  _ => context.premiumTextTertiary,
};

String painelLevelLabel(int? level) => switch (level) {
  1 => 'Baixo',
  2 => 'Médio',
  3 => 'Alto',
  _ => 'Sem nível',
};

String painelShortDay(DateTime day) {
  final d = day.day.toString().padLeft(2, '0');
  final m = day.month.toString().padLeft(2, '0');
  return '$d/$m';
}

/// Legenda em linha: bolinha colorida + texto.
class PainelLegend extends StatelessWidget {
  const PainelLegend({super.key, required this.items});

  final List<(Color, String)> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final (color, label) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: context.premiumTextSecondary,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

TextStyle painelAxisStyle(BuildContext context) =>
    TextStyle(fontSize: 10, color: context.premiumTextSecondary);
