import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'auth_bootstrap_redirect.dart';
import 'guest_story_redirect.dart';
import 'router_notifier.dart';
import '../access/app_access.dart';
import '../../core/session/oauth_role_selection_gate.dart';
import '../../core/session/session_controller.dart';
import '../../core/session/session_models.dart';
import '../../ui/components/app_shell.dart';
import '../../ui/screens/public_map_entry_screen.dart';
import '../../ui/screens/private_map_bootstrap_screen.dart';
import '../../ui/screens/login_screen.dart';
import '../../ui/screens/estadios_screen.dart';
import '../../modules/auth/pages/choose_role_page.dart';
import '../../modules/auth/pages/register_page.dart';
import '../../modules/auth/pages/recover_password_page.dart';
import '../../modules/auth/pages/reset_password_page.dart';
import '../../modules/agenda/presentation/pages/agenda_month_page.dart';
import '../../modules/agenda/presentation/pages/agenda_day_page.dart';
import '../../modules/agenda/presentation/pages/agenda_event_detail_page.dart';
import '../../modules/carteira/presentation/screens/carteira_cliente_screen.dart';
import '../../modules/carteira/presentation/screens/carteira_screen.dart';
import '../../modules/carteira/presentation/screens/oportunidades_detalhe_screen.dart';
import '../../ui/screens/publicacao_editor_screen.dart';
import '../../modules/settings/presentation/providers/user_profile_provider.dart';
import '../../../modules/settings/presentation/screens/settings_screen.dart';
import '../../../modules/settings/presentation/screens/edit_profile_screen.dart';
import '../../../modules/consultoria/clients/presentation/screens/client_list_screen.dart';
import '../../../modules/consultoria/clients/presentation/screens/client_form_screen.dart';
import '../../../modules/consultoria/clients/presentation/screens/client_detail_screen.dart';
import '../../../modules/consultoria/relatorios/presentation/relatorios_page.dart';
import '../../../modules/consultoria/relatorios/presentation/relatorio_detail_screen.dart';
import '../../../modules/consultoria/relatorios/presentation/relatorio_form_screen.dart';
// import '../../../modules/consultoria/reports/presentation/screens/report_detail_screen.dart';
import '../../../modules/consultoria/clients/presentation/screens/farm_detail_screen.dart';
import '../../../modules/consultoria/clients/presentation/screens/field_detail_screen.dart';
import '../../../modules/feedback/presentation/screens/feedback_screen.dart';
import '../../../modules/produtor/presentation/screens/producer_property_screen.dart';
import '../../../modules/produtor/presentation/screens/producer_calendar_screen.dart';
import '../../../modules/estoque/presentation/screens/estoque_screen.dart';
// ADR-012 — Módulo planos/
import '../../../modules/planos/presentation/screens/planos_screen.dart';
import '../../../modules/planos/presentation/screens/pagamento_screen.dart';
import '../../../modules/planos/presentation/screens/confirmacao_screen.dart';
import '../../../modules/planos/presentation/screens/meu_plano_screen.dart';
import '../../../modules/planos/presentation/screens/indicacoes_screen.dart';
import '../../../modules/marketing/domain/entities/marketing_case.dart';
import '../../../modules/marketing/presentation/screens/marketing_case_story_screen.dart';
import '../../../modules/dashboard/presentation/painel_screen.dart';

import 'app_routes.dart';

part 'app_router.g.dart';

@Riverpod(keepAlive: true)
GoRouter router(Ref ref) {
  // RouterNotifier lido com ref.read (não ref.watch) para garantir que
  // o GoRouter seja instanciado uma única vez e nunca recriado.
  // Mudanças de auth disparam notifyListeners() via refreshListenable
  // → GoRouter re-avalia apenas o redirect, sem destruir a navigation stack.
  final notifier = ref.read(routerNotifierProvider);

  // BUG-010: NÃO usar ref.watch(currentUserProfileProvider) aqui —
  // isso recriava o GoRouter inteiro a cada load de perfil (flash no reopen).
  // Listen + refreshRedirect reavalia só o redirect.
  ref.listen(currentUserProfileProvider, (_, __) {
    notifier.refreshRedirect();
  });

  return GoRouter(
    initialLocation: AppRoutes.publicMap,
    refreshListenable: notifier,
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      final path = state.uri.path;

      // 🛡 IPA-109 + BUG-010: janela de bootstrap.
      // Autenticado síncrono → /map (sem hop pelo mapa público).
      // SessionUnknown → null (PublicMapEntryScreen mostra hold estável).
      final bootRedirect = authBootstrapRedirect(
        isInitializing: notifier.isInitializing,
        session: session,
        currentPath: path,
      );
      if (bootRedirect != null) return bootRedirect;
      if (notifier.isInitializing) return null;

      final isAuth = notifier.isAuthenticated;
      final isRecovery = session is SessionPasswordRecovery;

      // Parede de auth. A story do case não entra: o visitante abre
      // /marketing/story e quem está logado não é mandado de volta ao /map.
      final isPublicRoute = isAuthWallRoute(path);

      // Sem sessão: rotas privadas voltam ao mapa público.
      if (!isAuth) {
        final guestRedirect = unauthenticatedRedirect(path);
        if (guestRedirect != null) return guestRedirect;
      }

      // Recovery: forçar /reset-password em qualquer outra rota
      if (isRecovery && path != AppRoutes.resetPassword) {
        return AppRoutes.resetPassword;
      }

      if (isAuth && !isRecovery) {
        if (session is SessionAuthenticated) {
          final needsRoleSelection = userNeedsRoleSelection(session.user);
          if (needsRoleSelection) {
            if (path != AppRoutes.chooseRole) {
              return AppRoutes.chooseRole;
            }
            return null;
          }
          if (path == AppRoutes.chooseRole) {
            return AppRoutes.map;
          }
        }

        // Autenticado nunca permanece em rota pública (evita CTA duplicado
        // AccessSoloForte + SmartButton.extended enquanto o perfil carrega).
        if (isPublicRoute) {
          return AppRoutes.map;
        }

        final profileAsync = ref.read(currentUserProfileProvider);
        if (profileAsync.isLoading || profileAsync.hasError) {
          return null;
        }

        final role = profileAsync.asData?.value?.role;
        if (!AppAccess.canAccessPath(role, path)) {
          return AppRoutes.map;
        }
      }

      return null;
    },
    routes: [
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.publicMap,
            builder: (_, __) => const PublicMapEntryScreen(),
          ),
          GoRoute(
            path: AppRoutes.login,
            builder: (_, __) => const LoginScreen(),
          ),
          GoRoute(
            path: AppRoutes.register,
            builder: (_, __) => const RegisterPage(),
          ),
          GoRoute(
            path: AppRoutes.recoverPassword,
            builder: (_, __) => const RecoverPasswordPage(),
          ),
          GoRoute(
            path: AppRoutes.resetPassword,
            builder: (_, __) => const ResetPasswordPage(),
          ),
          GoRoute(
            path: AppRoutes.chooseRole,
            builder: (_, __) => const ChooseRolePage(),
          ),
          GoRoute(
            path: AppRoutes.map,
            builder: (_, __) => const PrivateMapBootstrapScreen(),
          ),

          GoRoute(
            path: AppRoutes.settings,
            builder: (_, __) => const SettingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.settingsEditProfile,
            builder: (_, __) => const EditProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.reports,
            builder: (_, __) => const RelatoriosScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) {
                  final id = state.pathParameters['id']!;
                  return RelatorioDetailScreen(relatorioId: id);
                },
                routes: [
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) {
                      final id = state.pathParameters['id']!;
                      return RelatorioFormScreen(relatorioId: id);
                    },
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.agenda,
            builder: (_, __) => const AgendaMonthPage(),
            routes: [
              GoRoute(
                path: 'day',
                builder: (_, state) {
                  final dateStr = state.uri.queryParameters['date'];
                  final parsedDate = dateStr != null
                      ? DateTime.tryParse(dateStr)
                      : null;
                  final date = parsedDate ?? DateTime.now();
                  return AgendaDayPage(selectedDate: date);
                },
              ),
              GoRoute(
                path: 'event/:id',
                builder: (_, state) =>
                    AgendaEventDetailPage(eventId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.carteira,
            builder: (_, __) => const CarteiraScreen(),
            routes: [
              GoRoute(
                path: 'cliente/:clienteId',
                builder: (_, state) => CarteiraClienteScreen(
                  clienteId: state.pathParameters['clienteId']!,
                ),
              ),
              GoRoute(
                path: 'oportunidades/:clienteId',
                builder: (_, state) => OportunidadesDetalheScreen(
                  clienteId: state.pathParameters['clienteId']!,
                  clienteNome: state.uri.queryParameters['nome'] ?? 'Cliente',
                ),
              ),
            ],
          ),

          GoRoute(
            path: AppRoutes.clients,
            builder: (_, __) => const ClientListScreen(),
            routes: [
              GoRoute(
                path: 'novo',
                builder: (_, __) => const ClientFormScreen(),
              ),
              GoRoute(
                path: ':id',
                builder: (_, state) =>
                    ClientDetailScreen(clientId: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'fazendas/:farmId',
                    builder: (_, state) => FarmDetailScreen(
                      clientId: state.pathParameters['id']!,
                      farmId: state.pathParameters['farmId']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'talhoes/:fieldId',
                        builder: (_, state) => FieldDetailScreen(
                          farmId: state.pathParameters['farmId']!,
                          fieldId: state.pathParameters['fieldId']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.feedback,
            builder: (_, __) => const FeedbackScreen(),
          ),
          GoRoute(
            path: AppRoutes.producerProperty,
            builder: (_, __) => const ProducerPropertyScreen(),
          ),
          GoRoute(
            path: AppRoutes.producerCalendar,
            builder: (_, __) => const ProducerCalendarScreen(),
          ),
          GoRoute(
            path: AppRoutes.estoque,
            builder: (_, __) => const EstoqueScreen(),
          ),
          GoRoute(
            path: AppRoutes.painel,
            builder: (_, __) => const PainelScreen(),
          ),
          GoRoute(
            path: AppRoutes.estadios,
            builder: (_, __) => const EstadiosScreen(),
          ),
          // ════════════════════════════════════════════════════════════════
          // MÓDULO PLANOS — ADR-012
          // ════════════════════════════════════════════════════════════════
          GoRoute(
            path: AppRoutes.planos,
            builder: (_, __) => const PlanosScreen(),
          ),
          GoRoute(
            path: AppRoutes.meuPlano,
            builder: (_, __) => const MeuPlanoScreen(),
          ),
          GoRoute(
            path: AppRoutes.planosPagamento,
            builder: (_, state) {
              final extra = state.extra as Map<String, dynamic>?;
              final plano = extra?['plano'] as String? ?? 'bronze';
              return PagamentoScreen(plano: plano);
            },
          ),
          GoRoute(
            path: AppRoutes.planosConfirmacao,
            builder: (_, state) {
              final extra = state.extra as Map<String, dynamic>?;
              final plano = extra?['plano'] as String? ?? 'bronze';
              final checkoutUrl = extra?['checkoutUrl'] as String?;
              return ConfirmacaoScreen(plano: plano, checkoutUrl: checkoutUrl);
            },
          ),
          GoRoute(
            path: AppRoutes.planosIndicacoes,
            builder: (_, __) => const IndicacoesScreen(),
          ),
          // ════════════════════════════════════════════════════════════════
          // PUBLICAÇÕES — ADR-007
          // Rota top-level fora do namespace /map (contrato Map-First)
          // ════════════════════════════════════════════════════════════════
          GoRoute(
            path: '/publicacoes/edit',
            builder: (_, state) {
              final id = state.uri.queryParameters['id'] ?? '';
              return PublicacaoEditorScreen(publicacaoId: id);
            },
          ),
          // ════════════════════════════════════════════════════════════════
          // MARKETING — story fullscreen (fora de /map)
          // ════════════════════════════════════════════════════════════════
          GoRoute(
            path: AppRoutes.marketingStory,
            builder: (context, state) {
              final extra = state.extra;
              if (extra is! MarketingCase) {
                // Deep link / hot reload sem extra válido → mapa.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  GoRouter.of(context).go(AppRoutes.map);
                });
                return const SizedBox.shrink();
              }
              return MarketingCaseStoryScreen(marketingCase: extra);
            },
          ),
        ],
      ),
    ],
  );
}
