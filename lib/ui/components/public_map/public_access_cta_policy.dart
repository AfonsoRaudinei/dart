import '../../../core/router/app_routes.dart';
import '../../../core/session/session_models.dart';

/// Política do CTA público "Acessar SoloForte" e do SmartButton no shell.
///
/// Evita regressão do card fantasma no reopen (auth ainda em /public-map
/// enquanto o perfil carrega) e do FAB.extended sobreposto ao card.
///
/// Regras:
/// - CTA [AccessSoloForteButton]: só em [SessionPublic] (visitante confirmado)
/// - SideMenu e SmartButton autenticado: [shouldShowShellChrome]
/// - Seta da story para o visitante: [shouldShowGuestStoryBack] (sem menu)
bool shouldShowPublicAccessCta(SessionState session) =>
    session is SessionPublic;

/// SmartButton autenticado e SideMenu — ocultos em rotas públicas e para o visitante.
bool shouldShowShellChrome({
  required bool isAuthenticated,
  required bool isPublicRoute,
}) => isAuthenticated && !isPublicRoute;

/// Seta da story para quem não está logado. O menu lateral não entra aqui.
bool shouldShowGuestStoryBack({
  required bool isAuthenticated,
  required String path,
}) => !isAuthenticated && path == AppRoutes.marketingStory;
