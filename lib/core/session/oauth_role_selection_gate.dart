import 'package:supabase_flutter/supabase_flutter.dart';

/// OAuth (Apple/Google) sem confirmação explícita de papel no app.
bool userNeedsRoleSelection(User? user) {
  if (user == null) return false;
  if (user.userMetadata?['role_confirmed'] == true) return false;

  final identities = user.identities;
  if (identities == null || identities.isEmpty) return false;

  for (final identity in identities) {
    final provider = identity.provider.toLowerCase();
    if (provider == 'apple' || provider == 'google') {
      return true;
    }
  }
  return false;
}