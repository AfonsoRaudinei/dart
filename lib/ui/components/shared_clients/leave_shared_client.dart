import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/user_facing_error.dart';
import '../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../../modules/produtor/data/producer_link_models.dart';
import '../../../modules/produtor/data/producer_link_repository.dart';
import '../../../modules/produtor/data/producer_property_repository.dart';
import '../../screens/map/layers/linked_consultant_field_layer.dart';

/// Confirma a saída. Não fala em excluir o cadastro: ele continua com o dono.
Future<bool> confirmLeaveSharedClient(BuildContext context) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Sair deste compartilhamento?'),
      content: const Text(
        'Este cliente sai da sua lista. Os dados continuam com quem compartilhou.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Sair da lista'),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Revoga o vínculo desta conta e tira a cópia local. Devolve o erro, ou nulo.
Future<String?> leaveSharedClient(
  WidgetRef ref,
  ProducerLinkedClient client,
) async {
  try {
    await ref.read(producerLinkRepositoryProvider).leaveLink(client.link);
    ref
        .read(drawingControllerProvider)
        .dropLinkedMirrorsForClient(client.link.clientId);
    ref.invalidate(linkedConsultantMapClientsProvider);
    ref.invalidate(occurrenceShareClientIdsProvider);
    ref.invalidate(producerPropertyDashboardProvider);
    return null;
  } catch (error) {
    if (error is Exception) {
      final message = error.toString().replaceFirst('Exception: ', '').trim();
      if (message.isNotEmpty && !message.startsWith('Exception')) {
        return message;
      }
    }
    return userFacingError(error, action: 'Não foi possível sair da lista');
  }
}
