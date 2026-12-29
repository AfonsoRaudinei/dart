import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Conta Apple com identidade `apple` no Auth.
bool userHasAppleIdentity(User user) {
  final identities = user.identities;
  if (identities != null) {
    for (final identity in identities) {
      if (identity.provider.toLowerCase() == 'apple') return true;
    }
  }

  final provider = (user.appMetadata['provider'] as String?)?.toLowerCase();
  if (provider == 'apple') return true;

  final providers = user.appMetadata['providers'];
  if (providers is List) {
    for (final item in providers) {
      if (item.toString().toLowerCase() == 'apple') return true;
    }
  }
  return false;
}

/// `user_metadata.role_confirmed` só vale como escolha explícita quando é true.
bool isAppleRoleConfirmed(Object? value) {
  if (value == true) return true;
  if (value is String && value.trim().toLowerCase() == 'true') return true;
  return false;
}

/// Escolha de papel pendente depois do Sign in with Apple.
///
/// Não usa `perfis.role` nem `metadata.role`: o trigger grava `produtor`.
/// O sinal é o flag local, ou identidade Apple sem `role_confirmed`.
///
/// [metadataRole], [createdAt] e [now] permanecem na assinatura para
/// chamadas antigas; a decisão ignora esses valores.
bool isAppleRoleChoicePending({
  required bool hasLocalPendingFlag,
  required bool hasAppleIdentity,
  bool roleConfirmed = false,
  String? metadataRole,
  DateTime? createdAt,
  DateTime? now,
}) {
  if (hasLocalPendingFlag) return true;
  if (!hasAppleIdentity) return false;
  return !roleConfirmed;
}

bool isAppleRoleChoicePendingForUser({
  required User user,
  required bool hasLocalPendingFlag,
  DateTime? now,
}) {
  return isAppleRoleChoicePending(
    hasLocalPendingFlag: hasLocalPendingFlag,
    hasAppleIdentity: userHasAppleIdentity(user),
    roleConfirmed: isAppleRoleConfirmed(user.userMetadata?['role_confirmed']),
    metadataRole: user.userMetadata?['role'] as String?,
    createdAt: DateTime.tryParse(user.createdAt),
    now: now,
  );
}

/// UI e router leem este flag. O SessionController arma antes de
/// [SessionAuthenticated] para o redirect não mandar ao mapa.
class AppleRoleChoicePending extends Notifier<bool> {
  @override
  bool build() => false;

  void setPending(bool value) {
    if (state == value) return;
    state = value;
  }
}

final appleRoleChoicePendingProvider =
    NotifierProvider<AppleRoleChoicePending, bool>(AppleRoleChoicePending.new);
