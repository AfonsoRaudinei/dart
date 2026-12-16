import 'app_routes.dart';

/// Parede de auth do redirect (login e vitrine).
///
/// É a lista inline histórica do router, não [AppRoutes.publicRoutes]
/// (`'/'` não entra). `/marketing/story` também não: autenticado nela fica.
bool isAuthWallRoute(String path) =>
    path == AppRoutes.publicMap ||
    path == AppRoutes.login ||
    path == AppRoutes.register ||
    path == AppRoutes.recoverPassword ||
    path == AppRoutes.resetPassword;

/// Visitante sem sessão. `null` = pode ficar na rota.
///
/// `/marketing/story` abre sem login e não é parede de auth, então quem já
/// está logado não é expulso de volta para `/map`.
String? unauthenticatedRedirect(String path) {
  if (isAuthWallRoute(path) || path == AppRoutes.marketingStory) return null;
  return AppRoutes.publicMap;
}
