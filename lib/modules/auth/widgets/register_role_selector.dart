import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

/// Segmented control for registration profile: produtor vs consultor.
class RegisterRoleSelector extends StatelessWidget {
  const RegisterRoleSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = context.themeAccent;

    return Column(
      key: const Key('register_role_field'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tipo de Usuário',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: context.premiumTextPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Escolha como você vai usar o SoloForte.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: context.premiumTextSecondary,
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'produtor', label: Text('Produtor')),
            ButtonSegment(value: 'consultor', label: Text('Consultor')),
          ],
          selected: {value},
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            selectedForegroundColor: accent,
            selectedBackgroundColor: accent.withValues(alpha: 0.14),
            foregroundColor: context.premiumTextSecondary,
          ),
          onSelectionChanged: (Set<String> selected) {
            if (selected.isEmpty) return;
            onChanged(selected.first);
          },
        ),
      ],
    );
  }
}