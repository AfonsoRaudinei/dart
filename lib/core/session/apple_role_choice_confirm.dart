import 'apple_role_profile_cache.dart';
import 'user_role.dart';

/// Atualiza `perfis.role`. Devolve quantas linhas o update alcançou.
typedef AppleRoleProfileUpdate =
    Future<int> Function({
      required String userId,
      required String role,
      required String updatedAt,
    });

/// Cria a linha de `perfis` quando o update não achou o usuário.
typedef AppleRoleProfileUpsert =
    Future<void> Function({
      required String userId,
      required String name,
      required String role,
      required String updatedAt,
    });

typedef AppleRoleMetadataUpdate =
    Future<void> Function({required String role, required bool roleConfirmed});

typedef AppleRoleCacheInvalidate = Future<void> Function(String userId);

typedef AppleRolePendingClear = Future<void> Function(String userId);

/// Sequência de [SessionController.confirmAppleRoleChoice], com passos injetados.
///
/// Ordem: recusa papel desconhecido → `perfis.role` (upsert se 0 linhas) →
/// `user_metadata.role` + `role_confirmed` no mesmo update → apaga
/// `user_profile_cache` → só então limpa o flag pendente. Se o metadata
/// ou o cache falhar, o pendente permanece.
Future<void> confirmAppleRoleChoiceSequence({
  required String role,
  required String? userId,
  required String displayName,
  required String updatedAt,
  required AppleRoleProfileUpdate updateProfileRole,
  required AppleRoleProfileUpsert upsertProfile,
  required AppleRoleMetadataUpdate updateUserMetadataRole,
  required AppleRoleCacheInvalidate invalidateProfileCache,
  required AppleRolePendingClear clearPendingAppleRole,
}) async {
  final chosen = role.toUserRole();
  if (chosen.isUnknown) {
    throw Exception('Escolha Produtor ou Consultor para continuar.');
  }

  final id = (userId ?? '').trim();
  if (id.isEmpty) {
    throw Exception('Entre na sua conta para continuar.');
  }

  final updatedRows = await updateProfileRole(
    userId: id,
    role: chosen.value,
    updatedAt: updatedAt,
  );
  if (updatedRows == 0) {
    await upsertProfile(
      userId: id,
      name: displayName,
      role: chosen.value,
      updatedAt: updatedAt,
    );
  }

  await updateUserMetadataRole(role: chosen.value, roleConfirmed: true);

  try {
    await invalidateProfileCache(id);
  } catch (_) {
    throw Exception(kAppleRoleChoiceSaveError);
  }

  try {
    await clearPendingAppleRole(id);
  } catch (_) {}
}
