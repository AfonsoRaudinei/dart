/*
════════════════════════════════════════════════════════════════════
APP SHELL — ARQUITETURA STACK-BASED (SOLOFORTE)
════════════════════════════════════════════════════════════════════

Shell global refatorado para arquitetura Stack.

PROBLEMAS RESOLVIDOS:
1. ✅ SmartButton oculto no mapa enquanto o SideMenu está aberto (não cobre ações)
2. ✅ SideMenu como overlay controlado, não Drawer do Scaffold
3. ✅ Botão sempre visível, acima de tudo (z-index correto)
4. ✅ Deep link handler: recovery + signup com switch explícito
5. ✅ setSession com accessToken + refreshToken (SDK v2)
6. ✅ onAuthStateChange listener para passwordRecovery
7. ✅ Fallback fragment → query params
8. ✅ SnackBar em erros — sem silêncio

HIERARQUIA (z-index do Stack):
 ├── child (conteúdo da tela)
 ├── SideMenuOverlay (overlay do menu)
 └── SmartButton (sempre no topo)

REGRAS:
- SmartButton: visível exceto com SideMenu aberto no mapa
- SideMenu: Overlay controlado via provider, não Drawer
- Sem dependência de Scaffold endDrawer
════════════════════════════════════════════════════════════════════
*/
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:app_links/app_links.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/router/app_routes.dart';
import '../../core/session/auth_deep_link.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/session_models.dart';
import '../../core/utils/app_logger.dart';
import '../../core/state/map_ui_providers.dart';
import '../../core/state/side_menu_state.dart';
import '../../core/state/story_chrome_state.dart';
import '../../modules/consultoria/clients/presentation/farm_map_download_controller.dart';
import '../../modules/consultoria/occurrences/presentation/coordinators/occurrence_close_coordinator.dart';
import '../../modules/consultoria/occurrences/presentation/providers/occurrence_draft_provider.dart';
import '../../modules/drawing/presentation/coordinators/drawing_close_coordinator.dart';
import '../../modules/drawing/presentation/providers/drawing_provider.dart';
import 'map/map_sheet_state.dart';
import '../screens/map/providers/occurrence_form_guard_provider.dart';
import 'public_map/public_access_cta_policy.dart';
import 'side_menu_overlay.dart';
import 'smart_button.dart';
import '../../modules/dashboard/services/location_service.dart';

/// Passo do Voltar Android no shell. iOS não usa esta ordem.
@visibleForTesting
enum AndroidShellBackStep {
  dismissKeyboard,
  closeModal,
  closeSideMenu,
  goToMap,
  exitApp,
}

/// Ordem Map-First do Voltar Android: teclado, overlay, menu, `/map`, sair.
@visibleForTesting
AndroidShellBackStep resolveAndroidShellBackStep({
  required bool keyboardOpen,
  required bool modalOpen,
  required bool mapSheetOpen,
  required bool sideMenuOpen,
  required bool isOnMap,
}) {
  if (keyboardOpen) return AndroidShellBackStep.dismissKeyboard;
  if (modalOpen || mapSheetOpen) return AndroidShellBackStep.closeModal;
  if (sideMenuOpen) return AndroidShellBackStep.closeSideMenu;
  if (!isOnMap) return AndroidShellBackStep.goToMap;
  return AndroidShellBackStep.exitApp;
}

/// Navigator aninhado do [ShellRoute] — descendente do [AppShell].
///
/// O `builder` do shell recebe o `context` do navigator **pai**. Por isso
/// [Navigator.of] no AppShell resolve o raiz, não o navigator do shell.
/// O `child` do AppShell é esse navigator aninhado; esta busca desce a árvore
/// e devolve o primeiro [NavigatorState] encontrado.
@visibleForTesting
NavigatorState? findDescendantNavigatorState(BuildContext context) {
  NavigatorState? found;
  void visitor(Element element) {
    if (found != null) return;
    if (element is StatefulElement && element.state is NavigatorState) {
      found = element.state as NavigatorState;
      return;
    }
    element.visitChildElements(visitor);
  }

  context.visitChildElements(visitor);
  return found;
}

/// Inspeciona o topo do navigator do **shell**, nunca o raiz do PopScope.
@visibleForTesting
bool navigatorTopRouteIsModal(NavigatorState? navigator) {
  if (navigator == null) return false;
  Route<dynamic>? top;
  navigator.popUntil((route) {
    top ??= route;
    return true;
  });
  return top is PopupRoute;
}

/// Host estável do FAB global.
///
/// SmartButton já lê `GoRouterState.of(context)` no próprio build — não usar
/// `ValueKey(uri)` aqui: remonta o FAB a cada `go`/`push` e causa flash.
class _SmartButtonWrapper extends StatelessWidget {
  const _SmartButtonWrapper();

  @override
  Widget build(BuildContext context) => const SmartButton();
}

class AppShell extends ConsumerStatefulWidget {
  final Widget child;
  const AppShell({required this.child, super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  late final AppLinks _appLinks;
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<Uri>? _deepLinkSubscription;
  String? _pendingDeepLinkType;
  bool _androidBackInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initDeepLinks();
    _listenAuthChanges();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _deepLinkSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final locationService = LocationService();
    switch (state) {
      case AppLifecycleState.resumed:
        locationService.setAppLifecycleForeground(true);
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        locationService.setAppLifecycleForeground(false);
      case AppLifecycleState.detached:
        break;
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // LISTENER DE AUTH STATE — camada extra para passwordRecovery
  // O SDK Supabase emite AuthChangeEvent.passwordRecovery quando
  // detecta um token de recovery válido antes mesmo do app_links
  // capturar o URI. Este listener garante a navegação correta.
  // ─────────────────────────────────────────────────────────────────
  void _listenAuthChanges() {
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      data,
    ) {
      if (data.event == AuthChangeEvent.passwordRecovery) {
        AppLogger.debug(
          'passwordRecovery event — navegando para reset',
          tag: 'Auth',
        );
        if (mounted) {
          context.go(AppRoutes.resetPassword);
        }
        _pendingDeepLinkType = null;
        return;
      }

      if (_pendingDeepLinkType == 'signup' &&
          data.event == AuthChangeEvent.signedIn) {
        _pendingDeepLinkType = null;
        ref
            .read(sessionControllerProvider.notifier)
            .logout()
            .then((_) {
              if (!mounted) return;
              context.go(AppRoutes.login);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Email confirmado com sucesso! Faça login para continuar.',
                  ),
                  duration: Duration(seconds: 4),
                ),
              );
            })
            .catchError((e) {
              AppLogger.error(
                'Erro ao finalizar fluxo de signup',
                tag: 'DeepLink',
                error: e,
              );
              if (!mounted) return;
              context.go(AppRoutes.login);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Confirmação realizada. Faça login para continuar.',
                  ),
                ),
              );
            });
      }
    });
  }

  // ─────────────────────────────────────────────────────────────────
  // DEEP LINK — inicialização
  // ─────────────────────────────────────────────────────────────────
  void _initDeepLinks() {
    _appLinks = AppLinks();

    // Link recebido com app aberto (foreground)
    _deepLinkSubscription = _appLinks.uriLinkStream.listen(
      (uri) {
        _handleDeepLink(uri);
      },
      onError: (e) {
        AppLogger.error('Erro no stream', tag: 'DeepLink', error: e);
      },
    );

    // Link recebido que abriu o app (cold start)
    _appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) _handleDeepLink(uri);
        })
        .catchError((e) {
          AppLogger.error('Erro no getInitialLink', tag: 'DeepLink', error: e);
        });
  }

  // ─────────────────────────────────────────────────────────────────
  // DEEP LINK — handler principal
  //
  // Supabase envia tokens no fragment (#) ou em query params (?).
  // Tipos tratados:
  //   recovery → tela de nova senha
  //   signup   → confirmação de cadastro → login com SnackBar
  // ─────────────────────────────────────────────────────────────────
  void _handleDeepLink(Uri uri) {
    AppLogger.debug(
      'URI recebida — host: ${uri.host}, type: ${uri.path}',
      tag: 'DeepLink',
    );

    final intent = AuthDeepLinkIntent.parse(uri);

    AppLogger.debug(
      'type=${intent.type.name}, hasCredentials=${intent.hasCredentials}',
      tag: 'DeepLink',
    );

    if (intent.hasError) {
      _pendingDeepLinkType = null;
      AppLogger.error('Deep link de autenticação rejeitado', tag: 'DeepLink');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível validar este link. Solicite um novo email.',
            ),
          ),
        );
      }
      return;
    }

    if (intent.type == AuthDeepLinkType.unknown) {
      _pendingDeepLinkType = null;
      AppLogger.debug('Sem tipo de auth — ignorando.', tag: 'DeepLink');
      return;
    }

    _pendingDeepLinkType = intent.type.name;

    switch (intent.type) {
      case AuthDeepLinkType.recovery:
        // O SDK do Supabase Flutter já detecta a sessão no deep link
        // (detectSessionInUri=true por padrão). Não consumir o refresh_token
        // manualmente evita corrida com refresh token rotation.
        if (!intent.hasCredentials) {
          _pendingDeepLinkType = null;
          AppLogger.debug(
            'Recovery sem token/código — aguardando SDK ou exibindo erro.',
            tag: 'DeepLink',
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Link de recuperação inválido. Solicite um novo email.',
                ),
              ),
            );
          }
        }
        return;

      case AuthDeepLinkType.signup:
        // Mesma lógica do recovery: o SDK estabelece a sessão a partir do link.
        // O signOut final ocorre no listener de auth ao receber signedIn.
        if (!intent.hasCredentials) {
          AppLogger.debug(
            'Signup sem token/código — aguardando SDK ou exibindo fallback.',
            tag: 'DeepLink',
          );
          if (mounted) {
            context.go(AppRoutes.login);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Confirmação realizada. Faça login para continuar.',
                ),
              ),
            );
          }
          _pendingDeepLinkType = null;
        }
        return;

      case AuthDeepLinkType.unknown:
        _pendingDeepLinkType = null;
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    // ═══════════════════════════════════════════════════════════════
    // 1. VERIFICAR AUTENTICAÇÃO + ROTA
    // ═══════════════════════════════════════════════════════════════
    final session = ref.watch(sessionControllerProvider);

    if (session is SessionUnknown) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isAuth = session is SessionAuthenticated;
    final path = GoRouterState.of(context).uri.path;
    final isPublicRoute = AppRoutes.publicRoutes.contains(path);
    final sideMenuOpen = ref.watch(sideMenuOpenProvider);
    final routeLevel = AppRoutes.getLevel(path);
    final hideSmartButton =
        path == AppRoutes.marketingStory &&
        ref.watch(storyChromeHiddenProvider);
    final showShellChrome = shouldShowShellChrome(
      isAuthenticated: isAuth,
      isPublicRoute: isPublicRoute,
    );
    final showGuestStoryBack = shouldShowGuestStoryBack(
      isAuthenticated: isAuth,
      path: path,
    );

    ref.listen<Map<String, FarmMapDownloadJob>>(
      farmMapDownloadControllerProvider,
      (previous, next) {
        if (!showShellChrome) return;
        for (final item in farmMapDownloadNewSnackbars(
          previous: previous,
          next: next,
        )) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(item.message)));
          ref
              .read(farmMapDownloadControllerProvider.notifier)
              .acknowledgeSnackbar(item.farmId);
        }
      },
    );

    // ═══════════════════════════════════════════════════════════════
    // 2. SCAFFOLD SIMPLES (SEM DRAWER)
    // ═══════════════════════════════════════════════════════════════
    final scaffold = Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          // Camada 1: Conteúdo da tela (child)
          widget.child,

          // Camada 2: SideMenu Overlay (apenas se autenticado em rota privada)
          // Backdrop do menu NÃO bloqueia botão (z-index inferior)
          if (showShellChrome) const SideMenuOverlay(),

          // Camada 3: SmartButton (sempre no topo nas rotas privadas)
          // CTA público fica em PublicMapScreen (AccessSoloForteButton).
          // Evita FAB.extended "Acessar SoloForte" sobreposto ao card
          // quando a sessão autentica ainda em /public-map.
          // bottom: MediaQuery.padding.bottom + 16 respeita SafeArea
          // dinâmica de cada dispositivo (iPhone gesture bar = 34px,
          // Android sem barra = 0px), garantindo posição correta em todos.
          if ((showShellChrome || showGuestStoryBack) &&
              !(sideMenuOpen && routeLevel == RouteLevel.l0))
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 16,
              right: 16,
              child: IgnorePointer(
                ignoring: hideSmartButton,
                child: AnimatedOpacity(
                  opacity: hideSmartButton ? 0 : 1,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOut,
                  child: const _SmartButtonWrapper(),
                ),
              ),
            ),
        ],
      ),

      // Mapas não redimensionam com teclado (mas forms sim)
      resizeToAvoidBottomInset: false,
    );

    // Voltar/gesto Android: o menu usa `go`, então não há pilha. iOS intacto.
    final interceptAndroidBack =
        defaultTargetPlatform == TargetPlatform.android && showShellChrome;
    if (!interceptAndroidBack) return scaffold;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleAndroidBack());
      },
      child: scaffold,
    );
  }

  Future<void> _handleAndroidBack() async {
    if (!mounted || _androidBackInFlight) return;
    _androidBackInFlight = true;
    try {
      await _handleAndroidBackBody();
    } finally {
      _androidBackInFlight = false;
    }
  }

  Future<void> _handleAndroidBackBody() async {
    if (!mounted) return;

    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    // Nunca usar Navigator.of(context) aqui: o context do AppShell é o do
    // navigator raiz (builder do ShellRoute). maybePop nesse navigator
    // reentra no PopScope (canPop: false).
    final shellNavigator = findDescendantNavigatorState(context);
    final shellCanPop = shellNavigator?.canPop() ?? false;
    final shellTopIsModal = navigatorTopRouteIsModal(shellNavigator);
    var modalFlag = ref.read(isModalOpenProvider);
    if (modalFlag && !shellCanPop) {
      // Flag stale: o modal já fechou e o shell não tem rota para pop.
      ref.read(isModalOpenProvider.notifier).state = false;
      modalFlag = false;
    }
    final modalOpen = modalFlag || shellTopIsModal;
    final mapSheet = ref.read(mapSheetStateProvider);
    final mapSheetOpen =
        mapSheet != null &&
        (mapSheet.type == MapSheetType.draw ||
            mapSheet.type == MapSheetType.occurrences);
    final sideMenuOpen = ref.read(sideMenuOpenProvider);
    final path = GoRouterState.of(context).uri.path;
    final isOnMap =
        path == AppRoutes.map || path.startsWith('${AppRoutes.map}/');

    switch (resolveAndroidShellBackStep(
      keyboardOpen: keyboardOpen,
      modalOpen: modalOpen,
      mapSheetOpen: mapSheetOpen,
      sideMenuOpen: sideMenuOpen,
      isOnMap: isOnMap,
    )) {
      case AndroidShellBackStep.dismissKeyboard:
        FocusManager.instance.primaryFocus?.unfocus();
        return;
      case AndroidShellBackStep.closeModal:
        if (modalOpen) {
          // Modal/sheet: maybePop só no navigator do shell, nunca no raiz.
          if (shellCanPop && shellNavigator != null) {
            await shellNavigator.maybePop();
          }
          return;
        }
        await _closeMapStackSheet(mapSheet);
        return;
      case AndroidShellBackStep.closeSideMenu:
        ref.read(sideMenuOpenProvider.notifier).state = false;
        return;
      case AndroidShellBackStep.goToMap:
        context.go(AppRoutes.map);
        return;
      case AndroidShellBackStep.exitApp:
        await SystemNavigator.pop();
        return;
    }
  }

  Future<void> _closeMapStackSheet(MapSheetState? mapSheet) async {
    if (mapSheet == null || !mounted) return;

    if (mapSheet.type == MapSheetType.draw) {
      final decision = await DrawingCloseCoordinator.handle(
        context,
        controller: ref.read(drawingControllerProvider),
        intent: DrawingCloseIntent.dismissSheet,
      );
      if (!mounted || !decision.shouldCloseSheet) return;
      ref.read(mapSheetStateProvider.notifier).state = null;
      return;
    }

    if (mapSheet.type == MapSheetType.occurrences) {
      if (mapSheet.isCreatingOccurrence) {
        final canClose = await OccurrenceCloseCoordinator.confirmDiscardIfDirty(
          context,
          guard: ref.read(occurrenceFormGuardProvider),
        );
        if (!canClose || !mounted) return;
        // REGRA-OCC-5: limpeza explícita ao descartar. Ler o pin ANTES de zerar.
        final location = ref.read(pendingOccurrenceLocationProvider);
        if (location != null) {
          clearOccurrenceDraft(ref, location.latitude, location.longitude);
        }
      }
      ref.read(pendingOccurrenceLocationProvider.notifier).state = null;
      ref.read(occurrenceFormGuardProvider.notifier).state = null;
      ref.read(mapSheetStateProvider.notifier).state = null;
    }
  }
}
