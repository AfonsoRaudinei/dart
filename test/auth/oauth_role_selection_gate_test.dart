import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/session/oauth_role_selection_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

User _user({
  Map<String, dynamic>? userMetadata,
  List<UserIdentity>? identities,
}) {
  return User.fromJson({
    'id': 'user-1',
    'aud': 'authenticated',
    'created_at': '2026-01-01T00:00:00Z',
    'user_metadata': userMetadata,
    'identities': identities?.map((i) => i.toJson()).toList(),
  })!;
}

UserIdentity _identity(String provider) {
  return UserIdentity.fromMap({
    'id': 'id-$provider',
    'user_id': 'user-1',
    'identity_id': 'identity-$provider',
    'provider': provider,
  });
}

void main() {
  test('null user does not need role selection', () {
    expect(userNeedsRoleSelection(null), isFalse);
  });

  test('email-only user without role_confirmed does not need gate', () {
    final user = _user(
      userMetadata: {'role': 'produtor'},
      identities: [_identity('email')],
    );
    expect(userNeedsRoleSelection(user), isFalse);
  });

  test('apple user without role_confirmed needs selection', () {
    final user = _user(
      identities: [_identity('apple')],
    );
    expect(userNeedsRoleSelection(user), isTrue);
  });

  test('google user without role_confirmed needs selection', () {
    final user = _user(
      identities: [_identity('google')],
    );
    expect(userNeedsRoleSelection(user), isTrue);
  });

  test('oauth user with role_confirmed does not need selection', () {
    final user = _user(
      userMetadata: {'role_confirmed': true, 'role': 'consultor'},
      identities: [_identity('apple')],
    );
    expect(userNeedsRoleSelection(user), isFalse);
  });

  test('mixed identities: oauth without confirm still needs selection', () {
    final user = _user(
      identities: [_identity('email'), _identity('google')],
    );
    expect(userNeedsRoleSelection(user), isTrue);
  });
}