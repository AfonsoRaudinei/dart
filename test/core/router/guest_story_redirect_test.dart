import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/router/guest_story_redirect.dart';

void main() {
  group('unauthenticatedRedirect', () {
    test('visitante fica na story do case', () {
      expect(unauthenticatedRedirect(AppRoutes.marketingStory), isNull);
    });

    test('visitante em /map volta ao mapa público', () {
      expect(unauthenticatedRedirect(AppRoutes.map), AppRoutes.publicMap);
    });

    test('login e mapa público continuam abertos', () {
      expect(unauthenticatedRedirect(AppRoutes.login), isNull);
      expect(unauthenticatedRedirect(AppRoutes.publicMap), isNull);
      expect(unauthenticatedRedirect(AppRoutes.register), isNull);
      expect(unauthenticatedRedirect(AppRoutes.recoverPassword), isNull);
      expect(unauthenticatedRedirect(AppRoutes.resetPassword), isNull);
    });
  });

  group('isAuthWallRoute', () {
    test('story não expulsa quem está logado', () {
      expect(isAuthWallRoute(AppRoutes.marketingStory), isFalse);
    });

    test('vitrine e login continuam parede de auth', () {
      expect(isAuthWallRoute(AppRoutes.publicMap), isTrue);
      expect(isAuthWallRoute(AppRoutes.login), isTrue);
    });
  });

  group('classificação da story', () {
    test('não entra em publicRoutes e segue L1', () {
      expect(
        AppRoutes.publicRoutes.contains(AppRoutes.marketingStory),
        isFalse,
      );
      expect(AppRoutes.getLevel(AppRoutes.marketingStory), RouteLevel.l1);
    });

    test('o router usa o predicado do visitante', () {
      final source = File('lib/core/router/app_router.dart').readAsStringSync();
      expect(source.contains('unauthenticatedRedirect('), isTrue);
      expect(source.contains('isAuthWallRoute('), isTrue);
    });
  });
}
