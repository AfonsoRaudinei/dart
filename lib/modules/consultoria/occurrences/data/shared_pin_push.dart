import 'package:soloforte_app/core/utils/app_logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// O envio remoto só vale para ocorrência própria, ainda pendente, com cliente.
/// Edição já marcada como enviada e exclusão não disparam outro aviso.
bool shouldRequestSharedPinPush({
  required String syncStatus,
  required bool deleted,
  required String? clientId,
}) {
  if (deleted) return false;
  if ((clientId?.trim() ?? '').isEmpty) return false;
  const pending = {
    'local',
    'local_only',
    'pending_sync',
    'pending',
    'updated',
    'sync_error',
  };
  return pending.contains(syncStatus);
}

/// Pede o aviso com o app fechado. Sem a chave da Apple o servidor responde
/// e a sincronização segue.
Future<void> requestSharedPinPush(
  SupabaseClient supabase,
  String occurrenceId,
) async {
  try {
    await supabase.functions.invoke(
      'pin-push',
      body: {'occurrence_id': occurrenceId},
    );
  } catch (error) {
    AppLogger.warning(
      'Aviso remoto de ponto compartilhado não foi pedido',
      tag: 'OccurrenceSync',
      error: error,
    );
  }
}
