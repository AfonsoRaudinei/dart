import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/router/auth_bootstrap_redirect.dart';
import 'package:soloforte_app/core/session/session_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('authBootstrapRedirect Apple role', () {
    test('autenticado com escolha pendente vai para /login', () {
      expect(
        authBootstrapRedirect(
          isInitializing: true,
          session: SessionAuthenticated(_user()),
          currentPath: AppRoutes.publicMap,
          appleRoleChoicePending: true,
        ),
        AppRoutes.login,
      );
    });

    test('já em /login com escolha pendente permanece', () {
      expect(
        authBootstrapRedirect(
          isInitializing: true,
          session: SessionAuthenticated(_user()),
          currentPath: AppRoutes.login,
          appleRoleChoicePending: true,
        ),
        isNull,
      );
    });

    test('autenticado sem pendência segue para /map', () {
      expect(
        authBootstrapRedirect(
          isInitializing: true,
          session: SessionAuthenticated(_user()),
          currentPath: AppRoutes.publicMap,
        ),
        AppRoutes.map,
      );
    });
  });
}

User _user() => User.fromJson(const {
  'id': 'user-apple-boot',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'aud': 'authenticated',
  'created_at': '2026-12-28T18:00:00.000Z',
})!;
