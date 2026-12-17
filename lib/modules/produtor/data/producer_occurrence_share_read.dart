import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/app_logger.dart';

/// O servidor decide quem vê (RPC e policy): consultor que recebe não precisa
/// de plano, produtor precisa. Não repetir a regra aqui. Falha → vazio.
Future<Set<String>> fetchOccurrenceShareClientIds(SupabaseClient client) async {
  try {
    final rows = await client.rpc(
      'list_occurrence_share_client_ids_for_producer',
    );
    return clientIdsFromOccurrenceShareRpc(rows);
  } catch (error) {
    AppLogger.warning(
      'Falha ao ler quais clientes liberam ocorrências',
      tag: 'ProducerLink',
      error: error,
    );
    return const {};
  }
}

/// Linhas `{client_id}` dos RPCs do vínculo.
Set<String> clientIdsFromOccurrenceShareRpc(Object? rows) {
  final ids = <String>{};
  final list = rows is List ? rows : const [];
  for (final row in list) {
    if (row is! Map) continue;
    final id = (row['client_id'] as String?)?.trim();
    if (id != null && id.isNotEmpty) ids.add(id);
  }
  return ids;
}
