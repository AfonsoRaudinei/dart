import 'package:supabase_flutter/supabase_flutter.dart';

/// Campos do cadastro que o vínculo pode ler. `observacoes` e `perfil_*`
/// são do consultor e ficam fora. ADR-069.
const linkedClientColumns =
    'id, nome, name, telefone, phone, email, cidade, city, uf, state';

/// Texto do servidor; vazio vira nulo.
String? linkedTextOrNull(Object? value) {
  final text = value is String ? value.trim() : '';
  return text.isEmpty ? null : text;
}

/// `user_id` é o dono: a chave dos arquivos no Storage começa por ele.
const kLinkedOccurrenceColumns =
    'id, category, type, description, created_at, updated_at, latitude, '
    'longitude, deleted_at, client_id, field_id, status, andamento, '
    'responsavel_nome, tipo_ocorrencia, cultura, safra, cultivar, '
    'data_plantio, data_emergencia, data_fim_plantio, data_validacao, '
    'ciclo_dias, sementes_por_metro, estande_plantas, avaliacao_plantio, '
    'objetivo_plantio, avaliacao_emergencia, estadio_fenologico, '
    'recomendacoes, recomendacao_acao, recomendacao_dose, '
    'recomendacao_quando, metricas_json, nutrientes_json, categorias_json, '
    'notas_categorias_json, amostra_solo, amostra_codigo, amostra_coletor, '
    'amostra_tramite, amostra_laudo_texto, amostra_analises_json, '
    'user_id, photo_path, fotos_categorias_json, audio_path, '
    'audio_duration_sec';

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

/// Cadastro completo para o consultor copiar na própria conta (ADR-079).
/// Sem `perfil_*`. Sem a função, cai na leitura de identificação.
Future<List<dynamic>> fetchSharedConsultantCadastroRows(
  SupabaseClient client,
  String clientId,
) async {
  try {
    final rows = await client.rpc(
      'get_shared_consultant_cadastro',
      params: {'p_client_id': clientId},
    );
    final list = rows as List<dynamic>? ?? const [];
    if (list.isNotEmpty) return list;
  } on PostgrestException catch (error) {
    if (error.code != 'PGRST202') rethrow;
  }
  return fetchLinkedClientRows(client, clientId);
}

/// Outro consultor recebe também o documento e quem compartilhou (ADR-071).
/// A função devolve vazio para produtor; sem a função no servidor, segue a
/// leitura de contato.
Future<List<dynamic>> readSharedThenLinkedRows({
  required Future<dynamic> Function() viaSharedRpc,
  required Future<List<dynamic>> Function() viaLinked,
}) async {
  try {
    final rows = await viaSharedRpc() as List<dynamic>;
    if (rows.isNotEmpty) return rows;
  } on PostgrestException catch (error) {
    if (error.code != 'PGRST202') rethrow;
  }
  return viaLinked();
}

Future<List<dynamic>> fetchLinkedClientRows(
  SupabaseClient client,
  String clientId,
) {
  return readSharedThenLinkedRows(
    viaSharedRpc: () => client.rpc(
      'get_shared_client_for_consultant',
      params: {'p_client_id': clientId},
    ),
    viaLinked: () => _contactRows(client, clientId),
  );
}

Future<List<dynamic>> _contactRows(SupabaseClient client, String clientId) {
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
