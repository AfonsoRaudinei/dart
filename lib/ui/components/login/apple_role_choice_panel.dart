import 'package:flutter/material.dart';
import 'package:soloforte_app/modules/auth/widgets/register_role_selector.dart';

import 'gradient_button.dart';

/// Escolha Produtor / Consultor depois do primeiro Continuar com a Apple.
class AppleRoleChoicePanel extends StatelessWidget {
  const AppleRoleChoicePanel({
    super.key,
    required this.role,
    required this.onRoleChanged,
    required this.onContinue,
    this.isLoading = false,
  });

  final String role;
  final ValueChanged<String> onRoleChanged;
  final VoidCallback? onContinue;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('apple-role-choice-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RegisterRoleSelector(value: role, onChanged: onRoleChanged),
        const SizedBox(height: 20),
        GradientButton(
          key: const Key('apple-role-choice-continue'),
          text: 'Continuar',
          onPressed: isLoading ? null : onContinue,
          isLoading: isLoading,
          height: 50,
        ),
      ],
    );
  }
}
