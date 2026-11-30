import 'package:supabase_flutter/supabase_flutter.dart';

/// Campos do cadastro que o vínculo pode ler. `observacoes` e `perfil_*`
/// são do consultor e ficam fora. ADR-069.
const linkedClientColumns =
    'id, nome, name, telefone, phone, email, cidade, city, uf, state';

/// Usa a função do servidor. Enquanto ela não existir, pede só as colunas
/// permitidas. Outro erro sobe para o chamador cair no cache local.
Future<List<dynamic>> readLinkedClientRows({
  required Future<dynamic> Function() viaRpc,
  required Future<dynamic> Function() viaColumns,
}) async {
  try {
    return await viaRpc() as List<dynamic>;
  } on PostgrestException catch (error) {
    if (error.code != 'PGRST202') rethrow;
    return await viaColumns() as List<dynamic>;
  }
}

Future<List<dynamic>> fetchLinkedClientRows(
  SupabaseClient client,
  String clientId,
) {
  return readLinkedClientRows(
    viaRpc: () =>
        client.rpc('get_linked_client', params: {'p_client_id': clientId}),
    viaColumns: () => client
        .from('clients')
        .select(linkedClientColumns)
        .eq('id', clientId)
        .limit(1),
  );
}
