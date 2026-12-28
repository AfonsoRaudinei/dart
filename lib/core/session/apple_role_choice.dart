import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'user_role.dart';

/// Janela em que um cadastro Apple ainda conta como "acabou de criar a conta".
const Duration kAppleSignupRoleChoiceWindow = Duration(minutes: 15);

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

/// Escolha de papel pendente depois do Sign in with Apple.
///
/// Não usa `perfis.role`: o trigger grava `produtor` quando o metadata
/// vem sem papel. O sinal é o flag local, ou Apple + metadata ainda
/// sem produtor/consultor + conta recém-criada.
bool isAppleRoleChoicePending({
  required bool hasLocalPendingFlag,
  required bool hasAppleIdentity,
  required String? metadataRole,
  required DateTime? createdAt,
  DateTime? now,
}) {
  if (hasLocalPendingFlag) return true;
  if (!hasAppleIdentity) return false;
  if (!metadataRole.toUserRole().isUnknown) return false;
  if (createdAt == null) return false;

  final clock = (now ?? DateTime.now()).toUtc();
  final created = createdAt.toUtc();
  final age = clock.difference(created);
  if (age.isNegative) {
    return created.difference(clock) <= kAppleSignupRoleChoiceWindow;
  }
  return age <= kAppleSignupRoleChoiceWindow;
}

bool isAppleRoleChoicePendingForUser({
  required User user,
  required bool hasLocalPendingFlag,
  DateTime? now,
}) {
  return isAppleRoleChoicePending(
    hasLocalPendingFlag: hasLocalPendingFlag,
    hasAppleIdentity: userHasAppleIdentity(user),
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
