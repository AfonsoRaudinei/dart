import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';

/// Mensagem sanitizada quando o cache local do papel não pôde ser alinhado.
const String kAppleRoleChoiceSaveError =
    'Não deu para salvar o tipo de usuário. Tente de novo.';

/// Remove o cache local do perfil para [userId].
///
/// `getCurrentProfile` prefere cache mais novo que o remoto. Depois da
/// escolha Apple, um cache `produtor` (default do trigger) não pode vencer
/// o papel confirmado. Apagar a linha força a próxima leitura a ir ao remoto.
Future<void> invalidateUserProfileCacheForAppleRoleChoice({
  required String userId,
  Database? database,
}) async {
  final id = userId.trim();
  if (id.isEmpty) {
    throw StateError('user id vazio');
  }
  final db = database ?? await DatabaseHelper.instance.database;
  await db.delete('user_profile_cache', where: 'id = ?', whereArgs: [id]);
}

/// Espelha a regra de leitura do perfil: cache mais novo que o remoto vence.
bool localProfileCacheWinsOverRemote({
  required DateTime? cachedUpdatedAt,
  required DateTime? remoteUpdatedAt,
}) {
  if (cachedUpdatedAt == null) return false;
  final remote =
      remoteUpdatedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  return cachedUpdatedAt.toUtc().isAfter(remote.toUtc());
}
