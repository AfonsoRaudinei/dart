import '../../core/constants/app_version.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/core/services/connectivity_service.dart';
import 'package:soloforte_app/core/services/sync_orchestrator.dart';
import 'package:soloforte_app/core/services/sync_service.dart';
import 'package:soloforte_app/core/state/side_menu_state.dart';
import 'package:soloforte_app/ui/components/side_menu_quick_access.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/domain/plano_cache_unavailable_exception.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';

import 'package:soloforte_app/ui/components/side_menu_greeting.dart';
import 'package:soloforte_app/modules/agenda/presentation/providers/agenda_provider.dart';

part 'side_menu_overlay_sections.dart';

Color _menuAccent(BuildContext context) =>
    Theme.of(context).colorScheme.primary;

Color _menuIconBg(BuildContext context) =>
    _menuAccent(context).withValues(alpha: 0.08);

Color _menuBorder(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF2C2C2E)
      : const Color(0xFFE5E5E7);
}

bool _menuIsDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Alvo de toque do sync no header (mínimo 44). O texto reserva este
/// espaço à direita para não passar por baixo do ícone.
const double _kHeaderSyncButtonSize = 44;

/// Sombra suave dos cartões do menu (iOS premium); sem sombra no escuro.
List<BoxShadow> _menuCardShadows(BuildContext context) => _menuIsDark(context)
    ? const []
    : [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.07),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ];

/// Relevo discreto dos ícones (efeito 3D suave).
List<BoxShadow> _menuIconShadows(BuildContext context) => _menuIsDark(context)
    ? const []
    : [
        BoxShadow(
          color: _menuAccent(context).withValues(alpha: 0.22),
          blurRadius: 5,
          offset: const Offset(0, 2),
        ),
      ];

/// Fundo do menu em degradê leve (menos "folha branca").
Gradient? _menuGradient(BuildContext context) => _menuIsDark(context)
    ? null
    : const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF8F9FB), Color(0xFFECEFF4)],
      );

class SideMenuOverlay extends ConsumerWidget {
  const SideMenuOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOpen = ref.watch(sideMenuOpenProvider);

    if (!isOpen) return const SizedBox.shrink();

    final role = ref.watch(currentUserRoleProvider);

    final drawerWidth = math.min(
      MediaQuery.of(context).size.width * 0.88,
      390.0,
    );

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () {
              ref.read(sideMenuOpenProvider.notifier).state = false;
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
              builder: (context, value, child) {
                return Container(
                  color: Colors.black.withValues(alpha: 0.4 * value),
                );
              },
            ),
          ),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset((1 - value) * drawerWidth, 0),
                child: child,
              );
            },
            child: Drawer(
              width: drawerWidth,
              backgroundColor: _menuIsDark(context)
                  ? Theme.of(context).colorScheme.surface
                  : Colors.transparent,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(22),
                  bottomLeft: Radius.circular(22),
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _menuGradient(context),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(22),
                    bottomLeft: Radius.circular(22),
                  ),
                ),
                child: Column(
                  children: [
                    _buildHeader(context, ref),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                        child: _SideMenuContent(role: role),
                      ),
                    ),
                    _buildFooter(context, ref),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, WidgetRef ref) {
    final userProfileAsync = ref.watch(currentUserProfileProvider);
    final localProfile = ref.watch(profileProvider);

    final profile = userProfileAsync.asData?.value;
    final displayName = (profile?.fullName?.trim().isNotEmpty ?? false)
        ? profile!.fullName!
        : 'Usuário';
    final role = ref.watch(currentUserRoleProvider).value;
    final isConsultor = role.toUserRole().isConsultor;
    final now = DateTime.now();
    final greeting = greetingLine(now, profile?.fullName);
    // Consultor: contexto da agenda de hoje; demais perfis: o próprio perfil.
    final contextLine = isConsultor
        ? visitsContextLine(_pendingVisitsToday(ref, now))
        : _formatRole(role);

    ImageProvider<Object>? avatarImage;
    final localPath = localProfile.imagePath;
    if (localPath != null && File(localPath).existsSync()) {
      avatarImage = FileImage(File(localPath));
    } else if ((profile?.photoUrl?.trim().isNotEmpty ?? false)) {
      avatarImage = NetworkImage(profile!.photoUrl!);
    }

    final initial = displayName.trim().isNotEmpty
        ? displayName.trim().characters.first.toUpperCase()
        : 'U';
    final safeTop = MediaQuery.of(context).padding.top;

    return SizedBox(
      height: safeTop + 136,
      child: ClipRRect(
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(22)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Foto real de lavoura (plantio/colheita) em vez do logo borrado.
            Image.asset(
              menuHeaderPhotoOfWeekday(now),
              key: const Key('side_menu_header_photo'),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              // Sem a foto do dia da semana, usa a da safra (plantio/colheita).
              errorBuilder: (_, __, ___) =>
                  Image.asset(menuHeaderPhoto(now), fit: BoxFit.cover),
            ),
            // Véu escuro + toque do tema: garante contraste do texto branco.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.30),
                    Colors.black.withValues(alpha: 0.62),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: _menuAccent(context).withValues(alpha: 0.18),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                safeTop + 16,
                6 + _kHeaderSyncButtonSize + 12,
                14,
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.76),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: CircleAvatar(
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      backgroundImage: avatarImage,
                      child: avatarImage == null
                          ? Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          greeting,
                          key: const Key('side_menu_greeting'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          contextLine,
                          key: const Key('side_menu_greeting_context'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: safeTop + 6,
              right: 6,
              child: const _HeaderSyncButton(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context, WidgetRef ref) {
    final connectivity = ref.watch(connectivityStateProvider);
    final isOnline = connectivity.asData?.value == true;

    return Container(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        14,
        MediaQuery.of(context).padding.bottom + 10,
      ),
      decoration: BoxDecoration(
        color: _menuIsDark(context)
            ? Theme.of(context).colorScheme.surface
            : Colors.white.withValues(alpha: 0.7),
        border: Border(
          top: BorderSide(color: _menuBorder(context), width: 0.7),
        ),
      ),
      child: Row(
        children: [
          Image.asset(
            'assets/images/soloforte_logo.png',
            width: 30,
            height: 30,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SoloForte',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Text(
                  'Inteligência Agronômica',
                  style: TextStyle(fontSize: 9, color: Color(0xFF8E8E93)),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'Versão $kAppVersion',
                style: TextStyle(fontSize: 9, color: Color(0xFF8E8E93)),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isOnline
                          ? const Color(0xFF34C759)
                          : const Color(0xFF8E8E93),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isOnline ? 'Online' : 'Offline',
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xFF8E8E93),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Visitas de hoje que ainda não foram concluídas nem canceladas.
  int _pendingVisitsToday(WidgetRef ref, DateTime now) {
    final events = ref.watch(agendaProvider.select((s) => s.events));
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    return events
        .where(
          (e) =>
              !e.status.isFinished &&
              e.dataInicioPlanejada.isBefore(end) &&
              e.dataFimPlanejada.isAfter(start),
        )
        .length;
  }

  String _formatRole(String role) {
    return role.toUserRole().label;
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;

  const _SectionTitle(this.label);

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.outline,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _MenuPanel extends StatelessWidget {
  final List<Widget> children;

  const _MenuPanel({required this.children});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _menuBorder(context)),
        boxShadow: _menuCardShadows(context),
      ),
      child: Column(children: children),
    );
  }
}

class _MenuItem extends ConsumerWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final String route;
  final bool showDivider;

  const _MenuItem({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.route,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () => _closeAndNavigate(context, ref, route),
      child: Column(
        children: [
          SizedBox(
            height: 57,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _menuIconBg(context),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: _menuIconShadows(context),
                  ),
                  child: Icon(icon, color: _menuAccent(context), size: 18),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.outline,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(context).colorScheme.outlineVariant,
                  size: 20,
                ),
                const SizedBox(width: 9),
              ],
            ),
          ),
          if (showDivider) const Divider(height: 1, thickness: 0.6, indent: 55),
        ],
      ),
    );
  }
}

String buildIndicacaoSubtitle(UserPlan plano, int indicacoesValidadas) {
  switch (plano.plano) {
    case PlanoTipo.bronze:
      return '$indicacoesValidadas/5 para Prata';
    case PlanoTipo.prata:
      return '$indicacoesValidadas/10 para Ouro';
    case PlanoTipo.ouro:
      return '';
  }
}

class _MenuPlanoBadgeItem extends ConsumerWidget {
  const _MenuPlanoBadgeItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final planoAsync = ref.watch(planoAtivoProvider);

    return planoAsync.when(
      loading: () => const _AccountActionItem(
        icon: Icons.workspace_premium_rounded,
        label: 'Meu Plano',
        subtitle: 'Carregando...',
        showDivider: false,
      ),
      data: (plano) => _buildData(plano),
      error: (error, _) => _buildError(context, ref, error),
    );
  }

  Widget _buildData(UserPlan? plano) {
    String subtitle;
    String targetRoute = AppRoutes.meuPlano;

    if (plano == null) {
      subtitle = 'Sem plano';
      targetRoute = AppRoutes.meuPlano;
    } else if (plano.id == 'free') {
      subtitle = 'Sem plano pago';
    } else if (plano.expirado) {
      subtitle = 'Plano expirado';
      targetRoute = AppRoutes.meuPlano;
    } else if (plano.expiraEmBreve) {
      subtitle = '⚠️ Expira em ${plano.diasRestantes} dia(s)';
    } else {
      subtitle = '${plano.plano.label} · ${plano.diasRestantesLabel}';
    }

    return _MenuItem(
      icon: Icons.workspace_premium_rounded,
      label: 'Meu Plano',
      subtitle: subtitle,
      route: targetRoute,
      showDivider: false,
    );
  }

  Widget _buildError(BuildContext context, WidgetRef ref, Object error) {
    final errorText = error.toString().toLowerCase();
    final isNetwork =
        errorText.contains('socketexception') ||
        errorText.contains('failed host lookup') ||
        errorText.contains('network is unreachable') ||
        errorText.contains('connection refused') ||
        errorText.contains('no address associated') ||
        errorText.contains('networkrequestfailed');
    final isSession = isPlanoSessionOrRlsError(error);

    final subtitle = isNetwork
        ? 'Sem conexão'
        : isSession
        ? 'Sessão expirada — toque para abrir'
        : 'Toque para tentar de novo';

    return _AccountActionItem(
      icon: isNetwork ? Icons.wifi_off_outlined : Icons.error_outline,
      label: 'Meu Plano',
      subtitle: subtitle,
      iconColor: Theme.of(context).colorScheme.error,
      trailingIcon: Icons.refresh,
      showDivider: false,
      onTap: () {
        ref.invalidate(planoAtivoProvider);
        ref.read(sideMenuOpenProvider.notifier).state = false;
        final router = GoRouter.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          router.push(AppRoutes.meuPlano);
        });
      },
    );
  }
}

class _AccountActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color? iconColor;
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final bool showDivider;

  const _AccountActionItem({
    required this.icon,
    required this.label,
    this.subtitle,
    this.iconColor,
    this.trailingIcon,
    this.onTap,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveIconColor = iconColor ?? _menuAccent(context);

    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: Column(
        children: [
          SizedBox(
            height: 57,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: effectiveIconColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: effectiveIconColor, size: 18),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.outline,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailingIcon != null)
                  Icon(trailingIcon, color: effectiveIconColor, size: 19),
                const SizedBox(width: 10),
              ],
            ),
          ),
          if (showDivider) const Divider(height: 1, thickness: 0.6, indent: 55),
        ],
      ),
    );
  }
}

void _closeAndNavigate(BuildContext context, WidgetRef ref, String route) {
  ref.read(sideMenuOpenProvider.notifier).state = false;

  final router = GoRouter.of(context);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    router.go(route);
  });
}

class _HeaderSyncButton extends ConsumerWidget {
  const _HeaderSyncButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSyncing = ref.watch(
      syncOrchestratorProvider.select((orchestrator) => orchestrator.isSyncing),
    );
    final hasError = ref.watch(
      syncOrchestratorProvider.select(
        (orchestrator) => orchestrator.lastError != null,
      ),
    );

    return IconButton(
      key: const Key('side_menu_sync_button'),
      tooltip: 'Sincronizar agora',
      onPressed: isSyncing ? null : () => _startManualSync(context, ref),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(
        width: _kHeaderSyncButtonSize,
        height: _kHeaderSyncButtonSize,
      ),
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(_kHeaderSyncButtonSize),
        fixedSize: const Size.square(_kHeaderSyncButtonSize),
      ),
      icon: _headerSyncGlyph(context, isSyncing: isSyncing, hasError: hasError),
    );
  }
}

Widget _headerSyncGlyph(
  BuildContext context, {
  required bool isSyncing,
  required bool hasError,
}) {
  if (isSyncing) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
  }

  const icon = Icon(Icons.sync_rounded, color: Colors.white, size: 22);
  if (!hasError) return icon;

  return Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      icon,
      Positioned(
        top: -1,
        right: -1,
        child: Container(
          key: const Key('side_menu_sync_error_dot'),
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.error,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
        ),
      ),
    ],
  );
}

void _startManualSync(BuildContext context, WidgetRef ref) {
  final isOnline = ref.read(connectivityStateProvider).asData?.value == true;
  if (!isOnline) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sem conexão — sincroniza quando voltar online'),
      ),
    );
    return;
  }

  unawaited(ref.read(syncServiceProvider).sync());
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Sincronização iniciada'),
      duration: Duration(seconds: 2),
    ),
  );
}
