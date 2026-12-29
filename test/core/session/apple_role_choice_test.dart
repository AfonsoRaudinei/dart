import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/session/apple_role_choice.dart';
import 'package:soloforte_app/core/session/apple_role_profile_cache.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final now = DateTime.utc(2026, 12, 28, 18, 0);

  group('isAppleRoleChoicePending', () {
    test(
      'conta Apple nova, metadata sem papel, createdAt agora → escolher',
      () {
        expect(
          isAppleRoleChoicePending(
            hasLocalPendingFlag: false,
            hasAppleIdentity: true,
            roleConfirmed: false,
            metadataRole: null,
            createdAt: now,
            now: now,
          ),
          isTrue,
        );
      },
    );

    test('metadata.role já produtor sem role_confirmed → pergunta', () {
      expect(
        isAppleRoleChoicePending(
          hasLocalPendingFlag: false,
          hasAppleIdentity: true,
          roleConfirmed: false,
          metadataRole: 'produtor',
          createdAt: now,
          now: now,
        ),
        isTrue,
      );
    });

    test('metadata.role já consultor sem role_confirmed → pergunta', () {
      expect(
        isAppleRoleChoicePending(
          hasLocalPendingFlag: false,
          hasAppleIdentity: true,
          roleConfirmed: false,
          metadataRole: 'consultor',
          createdAt: now,
          now: now,
        ),
        isTrue,
      );
    });

    test(
      'conta antiga vinculando Apple, role_confirmed ausente → pergunta',
      () {
        expect(
          isAppleRoleChoicePending(
            hasLocalPendingFlag: false,
            hasAppleIdentity: true,
            roleConfirmed: false,
            metadataRole: 'produtor',
            createdAt: DateTime.utc(2026, 6, 1),
            now: now,
          ),
          isTrue,
        );
      },
    );

    test('role_confirmed true → não pergunta', () {
      expect(
        isAppleRoleChoicePending(
          hasLocalPendingFlag: false,
          hasAppleIdentity: true,
          roleConfirmed: true,
          metadataRole: 'produtor',
          createdAt: now,
          now: now,
        ),
        isFalse,
      );
    });

    test('flag local pede escolha mesmo se o bootstrap já rodou', () {
      expect(
        isAppleRoleChoicePending(
          hasLocalPendingFlag: true,
          hasAppleIdentity: true,
          roleConfirmed: true,
          metadataRole: 'produtor',
          createdAt: now,
          now: now,
        ),
        isTrue,
      );
    });

    test('conta só e-mail → não pergunta', () {
      expect(
        isAppleRoleChoicePending(
          hasLocalPendingFlag: false,
          hasAppleIdentity: false,
          roleConfirmed: false,
          metadataRole: null,
          createdAt: now,
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('isAppleRoleChoicePendingForUser', () {
    test('User Apple recém-criado sem role no metadata', () {
      final user = _user(
        createdAt: now.toIso8601String(),
        identities: [_appleIdentity()],
      );
      expect(
        isAppleRoleChoicePendingForUser(
          user: user,
          hasLocalPendingFlag: false,
          now: now,
        ),
        isTrue,
      );
    });

    test('User antigo com Apple ligada e metadata produtor ainda pergunta', () {
      final user = _user(
        createdAt: '2026-03-01T12:00:00.000Z',
        identities: [_emailIdentity(), _appleIdentity()],
        userMetadata: {'role': 'produtor'},
      );
      expect(
        isAppleRoleChoicePendingForUser(
          user: user,
          hasLocalPendingFlag: false,
          now: now,
        ),
        isTrue,
      );
    });

    test('User Apple com role_confirmed true não pergunta', () {
      final user = _user(
        createdAt: '2026-03-01T12:00:00.000Z',
        identities: [_appleIdentity()],
        userMetadata: {'role': 'consultor', 'role_confirmed': true},
      );
      expect(
        isAppleRoleChoicePendingForUser(
          user: user,
          hasLocalPendingFlag: false,
          now: now,
        ),
        isFalse,
      );
    });

    test('User só e-mail não pergunta', () {
      final user = _user(
        createdAt: '2026-03-01T12:00:00.000Z',
        identities: [_emailIdentity()],
        userMetadata: {'role': 'produtor'},
      );
      expect(
        isAppleRoleChoicePendingForUser(
          user: user,
          hasLocalPendingFlag: false,
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('cache local depois de confirmar Consultor', () {
    test('cache produtor mais novo que o remoto venceria sem invalidar', () {
      expect(
        localProfileCacheWinsOverRemote(
          cachedUpdatedAt: DateTime.utc(2026, 12, 28, 18, 5),
          remoteUpdatedAt: DateTime.utc(2026, 12, 28, 18, 0),
        ),
        isTrue,
      );
    });

    test('sem linha de cache o papel remoto Consultor pode prevalecer', () {
      expect(
        localProfileCacheWinsOverRemote(
          cachedUpdatedAt: null,
          remoteUpdatedAt: DateTime.utc(2026, 12, 28, 18, 0),
        ),
        isFalse,
      );
    });
  });
}

User _user({
  required String createdAt,
  List<Map<String, dynamic>>? identities,
  Map<String, dynamic>? userMetadata,
}) {
  return User.fromJson({
    'id': 'user-apple-role',
    'app_metadata': <String, dynamic>{},
    'user_metadata': userMetadata ?? <String, dynamic>{},
    'aud': 'authenticated',
    'created_at': createdAt,
    if (identities != null) 'identities': identities,
  })!;
}

Map<String, dynamic> _appleIdentity() => {
  'id': 'id-apple',
  'user_id': 'user-apple-role',
  'identity_id': 'apple-1',
  'provider': 'apple',
  'identity_data': <String, dynamic>{},
  'created_at': '2026-12-28T18:00:00.000Z',
  'last_sign_in_at': '2026-12-28T18:00:00.000Z',
};

Map<String, dynamic> _emailIdentity() => {
  'id': 'id-email',
  'user_id': 'user-apple-role',
  'identity_id': 'email-1',
  'provider': 'email',
  'identity_data': <String, dynamic>{},
  'created_at': '2026-03-01T12:00:00.000Z',
  'last_sign_in_at': '2026-03-01T12:00:00.000Z',
};
