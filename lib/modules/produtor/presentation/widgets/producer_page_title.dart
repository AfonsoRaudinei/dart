import 'package:flutter/material.dart';

import '../../../../ui/theme/premium/design_tokens.dart';

/// Título grande, como em Relatórios, Configurações e Meu Plano.
class ProducerPageTitle extends StatelessWidget {
  const ProducerPageTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: context.premiumTextPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
