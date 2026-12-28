import '../../../../core/constants/app_version.dart';
import 'dart:io';
import 'package:soloforte_app/ui/components/premium/premium_page_title.dart';
import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../ui/components/map/map_layer_preferences_section.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../../../core/router/app_routes.dart';
import 'package:soloforte_app/core/design/sf_icons.dart';
import 'package:soloforte_app/core/ui/sheets/soloforte_sheet.dart';
import 'dart:ui' as ui;
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/session/session_controller.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import '../providers/settings_providers.dart';
import '../providers/user_profile_provider.dart';
import '../../domain/settings_models.dart';
import '../../domain/entities/user_profile.dart';
import '../widgets/audit_trail_widget.dart';
import '../widgets/settings_accordion_card.dart';
import '../widgets/theme_typography_preview.dart';
import 'report_branding_screen.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/core/constants/external_links.dart';
import 'package:soloforte_app/core/ui/keyboard_dismiss.dart';
import 'package:soloforte_app/core/utils/user_facing_error.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userProfile = ref.watch(profileProvider);
    final userProfileAsync = ref.watch(currentUserProfileProvider);
    final currentThemeMode = ref.watch(themeProvider);

    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 96.0,
            backgroundColor: context.premiumBackground,
            surfaceTintColor: Colors.transparent,
            flexibleSpace: FlexibleSpaceBar(
              centerTitle: false,
              expandedTitleScale: 1.0,
              titlePadding: const EdgeInsets.only(left: 16, bottom: 14),
              title: Text(
                'Configurações',
                style: premiumPageTitleStyle(context),
              ),
              background: ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(color: Colors.transparent),
                ),
              ),
            ),
          ),

          SliverList(
            delegate: SliverChildListDelegate([
              const SizedBox(height: 16),
              SettingsAccordionCard(
                id: 'conta',
                title: 'Conta',
                summary: _accountSummary(userProfile, userProfileAsync),
                children: [
                  _buildProfileTile(
                    context,
                    ref,
                    userProfile,
                    userProfileAsync,
                  ),
                  _buildSwitchTile(
                    context,
                    title: 'Usar como ícone do app',
                    value: userProfile.useAsAppIcon,
                    onChanged: (val) => ref
                        .read(profileProvider.notifier)
                        .toggleUseAsAppIcon(val),
                  ),
                  _buildSubHeader(context, 'Dados cadastrais'),
                  _buildAccountProfileTile(context, userProfileAsync),
                  _buildSubHeader(context, 'Histórico de alterações'),
                  Consumer(
                    builder: (ctx, r, _) {
                      final auditAsync = r.watch(profileAuditTrailProvider);
                      return auditAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(16),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                        error: (_, __) => const SizedBox.shrink(),
                        data: (entries) => AuditTrailWidget(entries: entries),
                      );
                    },
                  ),
                  _buildActionTile(
                    context,
                    title: 'Excluir minha conta',
                    icon: SFIcons.delete,
                    isDestructive: true,
                    onTap: () => _showDeleteAccountConfirmation(context, ref),
                  ),
                ],
              ),
              SettingsAccordionCard(
                id: 'aparencia',
                title: 'Aparência',
                summary: _themeLabel(currentThemeMode),
                children: [
                  _buildThemeSelector(context, ref, currentThemeMode),
                  const ThemeTypographyPreview(),
                ],
              ),
              const SettingsAccordionCard(
                id: 'mapa',
                title: 'Mapa e ocorrências',
                summary: 'Pinos, categorias, camadas e cases',
                children: [MapLayerPreferencesSection()],
              ),
              SettingsAccordionCard(
                id: 'relatorios',
                title: 'Relatórios e marca',
                summary: 'Seu logo nos relatórios',
                children: [
                  _buildTile(
                    context,
                    title: 'Meu logo e relatórios',
                    // icone-acao: abre a tela de Meu Logo
                    icon: SFIcons.image,
                    onTap: () => _openReportBranding(context),
                  ),
                ],
              ),
              SettingsAccordionCard(
                id: 'offline',
                title: 'Dados offline',
                summary: 'Armazenamento e dados locais',
                children: [
                  _buildStorageUsageTile(context, ref),
                  _buildActionTile(
                    context,
                    title: 'Limpar dados locais',
                    icon: SFIcons.delete,
                    isDestructive: true,
                    onTap: () => _showClearConfirmation(context, ref),
                  ),
                ],
              ),
              SettingsAccordionCard(
                id: 'plano',
                title: 'Plano e sobre',
                summary: 'Meu plano, termos e privacidade',
                children: [
                  _buildTile(
                    context,
                    title: 'Meu Plano',
                    icon: SFIcons.plan,
                    onTap: () => context.go(AppRoutes.meuPlano),
                  ),
                  _buildTile(
                    context,
                    title: 'Termos de Serviço',
                    icon: SFIcons.terms,
                    onTap: () => _openUrl(ExternalLinks.termsOfUse),
                  ),
                  _buildTile(
                    context,
                    title: 'Política de Privacidade',
                    icon: SFIcons.privacy,
                    onTap: () => _openUrl(ExternalLinks.privacyPolicy),
                  ),
                  if (Platform.isIOS)
                    _buildTile(
                      context,
                      title: 'Avaliar o SoloForte',
                      icon: SFIcons.starOutline,
                      onTap: () => _openUrl(ExternalLinks.appStoreWriteReview),
                    ),
                ],
              ),
              _buildSection(context, [
                _buildActionTile(
                  context,
                  title: 'Sair do aplicativo',
                  icon: SFIcons.arrowLeft,
                  isDestructive: true,
                  onTap: () {
                    ref.read(sessionControllerProvider.notifier).logout();
                  },
                ),
              ]),

              const SizedBox(height: kFabSafeArea),
              Center(
                child: Text(
                  'SoloForte v$kAppVersion',
                  style:
                      (Theme.of(context).textTheme.labelMedium ??
                              const TextStyle())
                          .copyWith(color: context.premiumTextSecondary),
                ),
              ),
              const SizedBox(height: 20),
            ]),
          ),
        ],
      ),
    );
  }

  void _openReportBranding(BuildContext context) {
    SoloforteKeyboardDismiss.dismiss();
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ReportBrandingScreen()));
  }

  String _accountSummary(
    ProfileState profile,
    AsyncValue<UserProfile?> async,
  ) {
    final name = async.asData?.value?.fullName?.trim() ?? '';
    return name.isNotEmpty ? name : 'Foto, dados e histórico';
  }

  String _themeLabel(String id) => switch (id) {
    'green' => 'Verde',
    'blue' => 'Azul',
    'black' => 'Preto',
    _ => 'Tema do app',
  };

  Widget _buildSubHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
              .copyWith(color: context.premiumTextSecondary),
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context, List<Widget> children) {
    final List<Widget> dividedChildren = [];
    for (int i = 0; i < children.length; i++) {
      dividedChildren.add(children[i]);
      if (i < children.length - 1) {
        dividedChildren.add(const Divider(height: 1, indent: 56));
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: context.premiumSurface,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: Column(children: dividedChildren),
      ),
    );
  }

  // --- Tiles ---

  Widget _buildProfileTile(
    BuildContext context,
    WidgetRef ref,
    ProfileState profile,
    AsyncValue<UserProfile?> userProfileAsync,
  ) {
    File? imageFile;
    if (profile.imagePath != null && File(profile.imagePath!).existsSync()) {
      imageFile = File(profile.imagePath!);
    }

    final photoUrl = userProfileAsync.asData?.value?.photoUrl ?? '';
    ImageProvider<Object>? avatarImage;
    if (imageFile != null) {
      avatarImage = FileImage(imageFile);
    } else if (photoUrl.trim().isNotEmpty) {
      avatarImage = NetworkImage(photoUrl);
    }

    final textColor = context.premiumTextPrimary;
    final accent = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _showImagePicker(context, ref),
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.grey.shade300,
                  backgroundImage: avatarImage,
                  child: avatarImage == null
                      ? const Icon(SFIcons.person, size: 30, color: Colors.grey)
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      SFIcons.edit,
                      color: Theme.of(context).colorScheme.onPrimary,
                      size: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sua foto',
                  style:
                      (Theme.of(context).textTheme.bodyMedium ??
                              const TextStyle())
                          .copyWith(
                            fontWeight: FontWeight.w600,
                            color: textColor,
                            fontSize: 17,
                          ),
                ),
                Text(
                  'Toque para alterar',
                  style:
                      (Theme.of(context).textTheme.labelMedium ??
                              const TextStyle())
                          .copyWith(color: context.premiumTextSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showImagePicker(BuildContext context, WidgetRef ref) async {
    final v = SoloForteSheetVisuals.of(context);
    showSoloForteSheet(
      context: context,
      showDragHandle: false,
      builder: (sheetContext) {
        final isIos = soloForteSheetIsIos(sheetContext);
        final materialColor = isIos
            ? v.sheetBackground
            : Theme.of(context).cardColor;
        final iconColor = v.isIos ? v.iconStroke : null;
        final titleColor = v.isIos ? v.titleColor : null;
        final radius = v.sheetRadius;
        return Material(
          color: materialColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(SFIcons.camera, color: iconColor),
                title: Text('Câmera', style: TextStyle(color: titleColor)),
                onTap: () {
                  Navigator.pop(context);
                  ref
                      .read(profileProvider.notifier)
                      .updateImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: Icon(SFIcons.photoLibrary, color: iconColor),
                title: Text('Galeria', style: TextStyle(color: titleColor)),
                onTap: () {
                  Navigator.pop(context);
                  ref
                      .read(profileProvider.notifier)
                      .updateImage(ImageSource.gallery);
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThemeSelector(
    BuildContext context,
    WidgetRef ref,
    String currentTheme,
  ) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final themes = [
      {'id': 'green', 'color': const Color(0xFF34C759), 'label': 'Verde'},
      {'id': 'blue', 'color': const Color(0xFF1B6EE0), 'label': 'Azul'},
      {'id': 'black', 'color': const Color(0xFF1A1A1A), 'label': 'Preto'},
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, kFabSafeArea, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: themes.map((t) {
          final isSelected = t['id'] == currentTheme;
          return GestureDetector(
            onTap: () =>
                ref.read(themeProvider.notifier).setTheme(t['id'] as String),
            child: Column(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: t['color'] as Color,
                    shape: BoxShape.circle,
                    border: isSelected
                        ? Border.all(color: primaryColor, width: 3)
                        : Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: (t['color'] as Color).withValues(
                                alpha: 0.4,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: isSelected
                      ? const Icon(SFIcons.check, color: Colors.white)
                      : null,
                ),
                const SizedBox(height: 8),
                Text(
                  t['label'] as String,
                  style: isSelected
                      ? (Theme.of(context).textTheme.labelMedium ??
                                const TextStyle())
                            .copyWith(color: context.premiumTextSecondary)
                            .copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            )
                      : (Theme.of(context).textTheme.labelMedium ??
                                const TextStyle())
                            .copyWith(color: context.premiumTextSecondary),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAccountProfileTile(
    BuildContext context,
    AsyncValue<UserProfile?> userProfileAsync,
  ) {
    return userProfileAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (_, __) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Não foi possível carregar os dados cadastrais.',
          style: (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
              .copyWith(color: context.premiumTextSecondary),
        ),
      ),
      data: (profile) {
        if (profile == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Entre na sua conta para continuar.',
              style:
                  (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
                      .copyWith(color: context.premiumTextSecondary),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildInfoRow(
                context,
                'Nome',
                profile.fullName?.isNotEmpty == true
                    ? profile.fullName!
                    : 'Não informado',
              ),
              const SizedBox(height: 10),
              _buildInfoRow(context, 'E-mail', profile.email),
              const SizedBox(height: 10),
              _buildInfoRow(
                context,
                'Telefone',
                profile.phone?.isNotEmpty == true
                    ? _formatPhone(profile.phone!)
                    : 'Não informado',
              ),
              const SizedBox(height: 10),
              _buildInfoRow(
                context,
                'Perfil',
                profile.role?.isNotEmpty == true
                    ? _capitalize(profile.role!)
                    : 'Não informado',
              ),
              if (profile.creaNumber?.isNotEmpty == true) ...[
                const SizedBox(height: 10),
                _buildInfoRow(context, 'CREA/CFT', profile.creaNumber!),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.settingsEditProfile),
                  icon: const Icon(SFIcons.edit, size: 16),
                  label: const Text('Editar perfil'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.primary,
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoRow(BuildContext context, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style:
                (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
                    .copyWith(
                      color: context.premiumTextSecondary,
                      fontWeight: FontWeight.w600,
                    ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
                .copyWith(color: context.premiumTextPrimary),
          ),
        ),
      ],
    );
  }

  Widget _buildStorageUsageTile(BuildContext context, WidgetRef ref) {
    final storageAsync = ref.watch(storageUsageProvider);

    return storageAsync.when(
      data: (data) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildStatItem(context, 'Mapas', data['mapas'] ?? '0'),
            _buildStatItem(context, 'Dados', data['dados'] ?? '0'),
            _buildStatItem(context, 'Cache', data['cache'] ?? '0'),
          ],
        ),
      ),
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (_, __) => const SizedBox(),
    );
  }

  Widget _buildStatItem(BuildContext context, String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: (Theme.of(context).textTheme.titleMedium ?? const TextStyle())
              .copyWith(fontSize: 16),
        ),
        Text(
          label,
          style: (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
              .copyWith(color: context.premiumTextSecondary),
        ),
      ],
    );
  }

  Widget _buildSwitchTile(
    BuildContext context, {
    required String title,
    String? subtitle,
    required bool value,
    required Function(bool)? onChanged,
    IconData? icon,
  }) {
    final accent = Theme.of(context).colorScheme.primary;

    return SwitchListTile(
      value: value,
      onChanged: onChanged == null
          ? null
          : (val) {
              HapticFeedback.lightImpact();
              onChanged(val);
            },
      title: Text(
        title,
        style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
            .copyWith(color: context.premiumTextPrimary),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style:
                  (Theme.of(context).textTheme.labelMedium ?? const TextStyle())
                      .copyWith(color: context.premiumTextSecondary),
            )
          : null,
      secondary: icon != null
          ? Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, color: accent, size: 20),
            )
          : null,
      activeTrackColor: accent,
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required String title,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final accent = Theme.of(context).colorScheme.primary;

    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, color: accent, size: 20),
      ),
      title: Text(
        title,
        style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
            .copyWith(color: context.premiumTextPrimary),
      ),
      trailing: Icon(SFIcons.chevronRight, color: context.premiumTextTertiary),
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      dense: true,
    );
  }

  Widget _buildActionTile(
    BuildContext context, {
    required String title,
    required IconData icon,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive
        ? const Color(0xFFFF3B30)
        : Theme.of(context).colorScheme.primary;

    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        title,
        style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
            .copyWith(
              color: isDestructive ? color : context.premiumTextPrimary,
            ),
      ),
      onTap: () {
        if (isDestructive) {
          HapticFeedback.mediumImpact();
        } else {
          HapticFeedback.lightImpact();
        }
        onTap();
      },
      dense: true,
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showDeleteAccountConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir Conta'),
        content: const Text(
          'Esta ação é permanente e irreversível.\n\n'
          'Todos os seus dados serão removidos:\n'
          '• Perfil e configurações\n'
          '• Fazendas, talhões e visitas\n'
          '• Ocorrências e relatórios\n'
          '• Publicações e planos\n\n'
          'Deseja realmente excluir sua conta?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _executeDeleteAccount(context, ref);
            },
            child: const Text(
              'Excluir Permanentemente',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _executeDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    // Mostrar loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await ref.read(sessionControllerProvider.notifier).deleteAccount();
      // Dialog de loading será descartado automaticamente ao navegar para login
    } catch (e) {
      // Fechar loading
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userFacingError(e, action: 'Erro ao excluir conta')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showClearConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Limpar Dados Locais?'),
        content: const Text(
          'Isso removerá todos os dados baixados e mapas offline. Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final userId = LocalSessionIdentity.resolveUserId().trim();
              if (userId.isEmpty) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Faça login novamente para limpar dados locais.',
                      ),
                    ),
                  );
                }
                return;
              }
              try {
                await DatabaseHelper.instance.clearUserLocalData(userId);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Dados locais removidos com sucesso.'),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        userFacingError(e, action: 'Erro ao limpar dados'),
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Limpar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

String _capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Formata telefone brasileiro: (63) 98437-6572. Outros formatos ficam como estão.
String _formatPhone(String raw) {
  final d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length == 11) {
    return '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}';
  }
  if (d.length == 10) {
    return '(${d.substring(0, 2)}) ${d.substring(2, 6)}-${d.substring(6)}';
  }
  return raw;
}
