import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/session/session_models.dart';
import 'package:soloforte_app/ui/components/public_map/public_access_cta_policy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('shouldShowPublicAccessCta', () {
    test('true apenas para SessionPublic (visitante confirmado)', () {
      expect(shouldShowPublicAccessCta(const SessionPublic()), isTrue);
    });

    test(
      'false no bootstrap (SessionUnknown) — evita card fantasma no reopen',
      () {
        expect(shouldShowPublicAccessCta(const SessionUnknown()), isFalse);
      },
    );

    test('false quando autenticado — evita CTA duplicado com SmartButton', () {
      expect(
        shouldShowPublicAccessCta(SessionAuthenticated(_testUser())),
        isFalse,
      );
    });

    test('false em SessionPasswordRecovery', () {
      expect(
        shouldShowPublicAccessCta(SessionPasswordRecovery(_testUser())),
        isFalse,
      );
    });
  });

  group('shouldShowShellChrome', () {
    test('autenticado em rota privada → SmartButton/SideMenu visíveis', () {
      expect(
        shouldShowShellChrome(isAuthenticated: true, isPublicRoute: false),
        isTrue,
      );
    });

    test(
      'autenticado ainda em /public-map → chrome oculto (anti-regressão)',
      () {
        expect(
          shouldShowShellChrome(isAuthenticated: true, isPublicRoute: true),
          isFalse,
        );
      },
    );

    test('visitante nunca vê o chrome autenticado do shell', () {
      expect(
        shouldShowShellChrome(isAuthenticated: false, isPublicRoute: true),
        isFalse,
      );
      expect(
        shouldShowShellChrome(isAuthenticated: false, isPublicRoute: false),
        isFalse,
      );
    });
  });

  group('shouldShowGuestStoryBack', () {
    test('visitante na story vê a seta', () {
      expect(
        shouldShowGuestStoryBack(
          isAuthenticated: false,
          path: AppRoutes.marketingStory,
        ),
        isTrue,
      );
    });

    test('autenticado na story usa o chrome normal', () {
      expect(
        shouldShowGuestStoryBack(
          isAuthenticated: true,
          path: AppRoutes.marketingStory,
        ),
        isFalse,
      );
    });

    test('visitante no mapa público não ganha a seta da story', () {
      expect(
        shouldShowGuestStoryBack(
          isAuthenticated: false,
          path: AppRoutes.publicMap,
        ),
        isFalse,
      );
    });
  });
}

User _testUser() => User.fromJson(const {
  'id': 'user-cta-policy',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'aud': 'authenticated',
  'created_at': '2026-07-20T12:00:00.000Z',
})!;
