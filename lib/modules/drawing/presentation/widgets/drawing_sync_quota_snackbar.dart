import 'package:flutter/material.dart';

/// Copy curta quando o sync de Desenho atinge o teto (ADR-066 §6).
void showDrawingSyncQuotaLimitSnackBar(
  BuildContext context, {
  required int omittedCount,
  required VoidCallback onVerPlanos,
}) {
  if (omittedCount <= 0) return;
  final message = omittedCount == 1
      ? '1 talhão ficou no aparelho: limite do plano na nuvem.'
      : '$omittedCount talhões ficaram no aparelho: limite do plano na nuvem.';
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 5),
      action: SnackBarAction(
        label: 'Ver planos',
        onPressed: onVerPlanos,
      ),
    ),
  );
}