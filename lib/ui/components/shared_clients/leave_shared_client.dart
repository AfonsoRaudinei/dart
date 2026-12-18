import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/i_shared_consultant_cadastro_writer_provider.dart';
import '../../../core/utils/user_facing_error.dart';
import '../../../modules/consultoria/clients/presentation/providers/clients_providers.dart';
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
    ref.invalidate(clientsListProvider);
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

/// Confirma a saída da ficha copiada. O cadastro fica; o aviso some.
Future<bool> confirmLeaveCopiedSharedCadastro(BuildContext context) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Sair do compartilhamento?'),
      content: const Text('O cadastro continua com você. O aviso some.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Sair do compartilhamento'),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Sai do vínculo pela ficha própria. O cadastro permanece e o aviso some.
Future<String?> leaveCopiedSharedCadastro(
  WidgetRef ref,
  String localClientId,
) async {
  try {
    final writer = ref.read(sharedConsultantCadastroWriterProvider);
    String? sourceId;
    for (final candidate in await writer.materializedSourceClientIds()) {
      if (await writer.localClientIdForSource(candidate) == localClientId) {
        sourceId = candidate;
        break;
      }
    }
    if (sourceId == null || sourceId.isEmpty) {
      return 'Não achei este compartilhamento. Toque em Sincronizar.';
    }

    ProducerLinkedClient? linked;
    try {
      final clients = await ref
          .read(producerLinkRepositoryProvider)
          .loadLinkedConsultantData();
      for (final client in clients) {
        if (client.link.clientId == sourceId) {
          linked = client;
          break;
        }
      }
    } catch (_) {
      linked = null;
    }

    if (linked != null) {
      final leaveError = await leaveSharedClient(ref, linked);
      if (leaveError != null) return leaveError;
    } else {
      await writer.markLeft(sourceId);
    }

    ref.invalidate(clientsListProvider);
    ref.invalidate(clientDetailProvider(localClientId));
    return null;
  } catch (error) {
    return userFacingError(
      error,
      action: 'Não foi possível sair do compartilhamento',
    );
  }
}
