import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/session/session_controller.dart';
import 'package:soloforte_app/core/utils/user_facing_error.dart';

// Confirmações destrutivas das Configurações (excluir conta, limpar dados locais).

void showDeleteAccountConfirmation(BuildContext context, WidgetRef ref) {
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Excluir Conta'),
      content: const Text(
        'Esta ação é permanente e irreversível.\n\n'
        'Todos os seus dados serão removidos:\n'
        '• Perfil e configurações\n'
        '• Fazendas, talhões e visitas\n'
        '• Ocorrências e relatórios\n'
        '• Publicações e planos\n\n'
        'Deseja realmente excluir sua conta?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(dialogContext);
            _executeDeleteAccount(context, ref);
          },
          child: const Text(
            'Excluir Permanentemente',
            style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
}

Future<void> _executeDeleteAccount(BuildContext context, WidgetRef ref) async {
  // Mostrar loading
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  try {
    await ref.read(sessionControllerProvider.notifier).deleteAccount();
    // Dialog de loading será descartado automaticamente ao navegar para login
  } catch (e) {
    // Fechar loading
    if (context.mounted) Navigator.of(context).pop();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(userFacingError(e, action: 'Erro ao excluir conta')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

void showClearLocalDataConfirmation(BuildContext context, WidgetRef ref) {
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Limpar Dados Locais?'),
      content: const Text(
        'Isso removerá todos os dados baixados e mapas offline. Essa ação não pode ser desfeita.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () async {
            Navigator.pop(dialogContext);
            final userId = LocalSessionIdentity.resolveUserId().trim();
            if (userId.isEmpty) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Faça login novamente para limpar dados locais.',
                    ),
                  ),
                );
              }
              return;
            }
            try {
              await DatabaseHelper.instance.clearUserLocalData(userId);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Dados locais removidos com sucesso.'),
                  ),
                );
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      userFacingError(e, action: 'Erro ao limpar dados'),
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('Limpar', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
}
