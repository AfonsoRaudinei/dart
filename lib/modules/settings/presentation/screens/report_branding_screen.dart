import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import 'package:soloforte_app/core/contracts/i_report_branding_entitlement_provider.dart';
import 'package:soloforte_app/core/html_templates/relatorio_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/report_header_band.dart';
import 'package:soloforte_app/core/extensions/context_extensions.dart';
import 'package:soloforte_app/core/ui/keyboard_dismiss.dart';
import '../../domain/settings_models.dart';
import 'package:soloforte_app/core/utils/user_facing_error.dart';
import '../providers/settings_providers.dart';
import '../widgets/report_branding_paid_gate.dart';
import '../widgets/report_footer_banner_section.dart';

class ReportBrandingScreen extends ConsumerStatefulWidget {
  const ReportBrandingScreen({super.key});

  @override
  ConsumerState<ReportBrandingScreen> createState() =>
      _ReportBrandingScreenState();
}

class _ReportBrandingScreenState extends ConsumerState<ReportBrandingScreen> {
  late final TextEditingController _brandNameController;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(reportBrandingProvider).brandName ?? '';
    _brandNameController = TextEditingController(text: initial);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(reportBrandingProvider.notifier);
      notifier.reloadLocal();
      unawaited(() async {
        await notifier.refreshRemote();
        if (!mounted) return;
        final name = ref.read(reportBrandingProvider).brandName ?? '';
        if (_brandNameController.text == initial) {
          _brandNameController.text = name;
        }
      }());
    });
  }

  @override
  void dispose() {
    SoloforteKeyboardDismiss.dismiss();
    _brandNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final branding = ref.watch(reportBrandingProvider);
    // ADR-012 Adendo 3: editar a marca dos relatórios é do plano pago.
    final entitled = ref.watch(reportBrandingEntitlementProvider);
    final customLogoPath = branding.logoPath?.trim();
    final hasRemoteLogo = customLogoPath?.startsWith('http') ?? false;
    final hasLocalLogo =
        customLogoPath != null &&
        customLogoPath.isNotEmpty &&
        File(customLogoPath).existsSync();
    final hasCustomLogo = hasRemoteLogo || hasLocalLogo;
    final displayName = branding.hasCustomBrandName
        ? branding.brandName!.trim()
        : 'SoloForte';

    return Scaffold(
      backgroundColor: context.premiumBackground,
      appBar: AppBar(
        backgroundColor: context.premiumBackground,
        surfaceTintColor: Colors.transparent,
        title: const Text('Meu Logo'),
      ),
      body: SoloforteKeyboardDismiss(
        child: ListView(
          // Folga do SmartButton global: a chave da faixa fica no fim da lista.
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + context.fabSafeBottomPadding,
          ),
          children: [
            if (entitled != true)
              ReportBrandingPaidGate(
                checking: entitled == null,
                hasSavedBranding: branding.isCustomized,
              )
            else ...[
              _PreviewCard(
                displayName: displayName,
                customLogoSource: hasCustomLogo ? customLogoPath : null,
                customized: branding.isCustomized,
              ),
              const SizedBox(height: 16),
              Text(
                'Nome exibido nos relatórios',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _brandNameController,
                onTapOutside: (_) => SoloforteKeyboardDismiss.dismiss(),
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: 'Ex.: Agro Forte Consultoria',
                  filled: true,
                  fillColor: context.premiumSurface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (value) {
                  ref
                      .read(reportBrandingProvider.notifier)
                      .updateBrandName(value);
                },
              ),
              const SizedBox(height: 16),
              Text(
                'Meu Logo',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Use PNG ou JPG, até 2 MB. O logo aparece no login e no topo dos relatórios. O rodapé continua com a marca SoloForte.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.premiumTextSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: () => _pickLogo(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Galeria'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickLogo(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Câmera'),
                  ),
                  OutlinedButton.icon(
                    onPressed: branding.isCustomized
                        ? () async {
                            _brandNameController.clear();
                            await ref
                                .read(reportBrandingProvider.notifier)
                                .reset();
                          }
                        : null,
                    icon: const Icon(Icons.restart_alt_outlined),
                    label: const Text('Padrão SoloForte'),
                  ),
                ],
              ),
              if (hasCustomLogo) ...[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () =>
                      ref.read(reportBrandingProvider.notifier).clearLogo(),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remover logo'),
                ),
              ],
              const SizedBox(height: 24),
              ReportBannerSection(
                branding: branding,
                logoSource: hasCustomLogo ? customLogoPath : null,
              ),
              const SizedBox(height: 24),
              ReportFooterBannerSection(branding: branding),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickLogo(ImageSource source) async {
    try {
      final result = await ref
          .read(reportBrandingProvider.notifier)
          .updateLogo(source);
      if (!mounted) return;
      final message = result.error ?? result.warning;
      if (message == null || message.isEmpty) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userFacingError(e, action: 'Não deu para salvar o logo'),
          ),
        ),
      );
    }
  }
}

class _PreviewCard extends StatelessWidget {
  final String displayName;
  final String? customLogoSource;
  final bool customized;

  const _PreviewCard({
    required this.displayName,
    required this.customLogoSource,
    required this.customized,
  });

  @override
  Widget build(BuildContext context) {
    final issuerImage = customLogoSource != null
        ? DecorationImage(
            image: customLogoSource!.startsWith('http')
                ? NetworkImage(customLogoSource!)
                : FileImage(File(customLogoSource!)),
            fit: BoxFit.contain,
          )
        : const DecorationImage(
            image: AssetImage('assets/images/soloforte_logo.png'),
            fit: BoxFit.contain,
          );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.premiumSurface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Prévia de assinatura',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: context.premiumBackground,
                  borderRadius: BorderRadius.circular(12),
                  image: issuerImage,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      customized
                          ? 'Cabeçalho com identidade personalizada'
                          : 'Cabeçalho padrão SoloForte',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.premiumTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          const Row(
            children: [
              Expanded(
                child: _FooterBrandPreview(
                  title: 'Emissor',
                  subtitle: 'Logo e nome configurados',
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _FooterBrandPreview(
                  title: 'SoloForte',
                  subtitle: 'Plataforma de relatórios',
                  assetLogo: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FooterBrandPreview extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool assetLogo;

  const _FooterBrandPreview({
    required this.title,
    required this.subtitle,
    this.assetLogo = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.premiumBackground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: context.premiumSurface,
              borderRadius: BorderRadius.circular(8),
              image: assetLogo
                  ? const DecorationImage(
                      image: AssetImage('assets/images/soloforte_logo.png'),
                      fit: BoxFit.contain,
                    )
                  : null,
            ),
            child: assetLogo
                ? null
                : const Icon(Icons.business_outlined, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.premiumTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Faixa do topo dos relatórios: arte do emissor (ou laranja padrão), corte
/// ajustável e selo do logo sobre a faixa.
class ReportBannerSection extends ConsumerStatefulWidget {
  final ReportBrandingState branding;
  final String? logoSource;

  const ReportBannerSection({
    super.key,
    required this.branding,
    required this.logoSource,
  });

  @override
  ConsumerState<ReportBannerSection> createState() =>
      _ReportBannerSectionState();
}

class _ReportBannerSectionState extends ConsumerState<ReportBannerSection> {
  bool _busy = false;
  double? _dragFocus;
  double? _dragLogoScale;
  double? _sourceAspect;
  String? _measuredSource;
  ImageStream? _sourceStream;
  ImageStreamListener? _sourceListener;

  @override
  void dispose() {
    _stopMeasuring();
    super.dispose();
  }

  void _stopMeasuring() {
    final listener = _sourceListener;
    if (listener != null) _sourceStream?.removeListener(listener);
    _sourceStream = null;
    _sourceListener = null;
  }

  /// Mede a imagem original: o ajuste de altura só faz sentido quando ela é
  /// mais alta que a faixa.
  void _measureSource(String? path) {
    if (path == _measuredSource) return;
    _measuredSource = path;
    _sourceAspect = null;
    _stopMeasuring();
    if (path == null || !File(path).existsSync()) return;
    final stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      if (!mounted || _measuredSource != path) return;
      final image = info.image;
      setState(() => _sourceAspect = image.width / image.height);
    }, onError: (_, _) {});
    stream.addListener(listener);
    _sourceStream = stream;
    _sourceListener = listener;
  }

  @override
  Widget build(BuildContext context) {
    final branding = widget.branding;
    final bannerPath = branding.bannerPath?.trim();
    final hasBannerFile =
        bannerPath != null &&
        bannerPath.isNotEmpty &&
        File(bannerPath).existsSync();
    final sourcePath = branding.bannerSourcePath?.trim();
    final hasSource =
        hasBannerFile &&
        sourcePath != null &&
        sourcePath.isNotEmpty &&
        File(sourcePath).existsSync();
    _measureSource(hasSource ? sourcePath : null);
    final canAdjust =
        hasSource &&
        _sourceAspect != null &&
        _sourceAspect! < ReportHeaderBand.aspectRatio - 0.01;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Faixa do topo',
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Troque a faixa laranja pela arte da sua empresa ou campanha. '
          'Use ${ReportHeaderBand.recommendedWidth} × '
          '${ReportHeaderBand.recommendedHeight} px, sem texto pequeno. A '
          'faixa aparece no topo do relatório (HTML e PDF) e na capa do '
          'PowerPoint.',
          style: textTheme.bodySmall?.copyWith(
            color: context.premiumTextSecondary,
          ),
        ),
        const SizedBox(height: 12),
        ReportBannerPreview(
          bannerPath: hasBannerFile ? bannerPath : null,
          sourcePath: _dragFocus != null && hasSource ? sourcePath : null,
          focusY: _dragFocus ?? branding.bannerFocusY,
          logoSource: branding.logoOnBanner ? widget.logoSource : null,
          logoScale: _dragLogoScale ?? branding.logoScale,
        ),
        if (canAdjust) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.height, size: 18),
              const SizedBox(width: 8),
              Text('Altura do corte', style: textTheme.bodyMedium),
              Expanded(
                child: Slider(
                  value: (_dragFocus ?? branding.bannerFocusY).clamp(0.0, 1.0),
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _dragFocus = value),
                  onChangeEnd: _busy ? null : _applyFocus,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _pickBanner,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wallpaper_outlined),
              label: Text(hasBannerFile ? 'Trocar arte' : 'Enviar arte'),
            ),
            OutlinedButton.icon(
              onPressed: _busy || !branding.hasCustomBanner
                  ? null
                  : () => _run(
                      () => ref
                          .read(reportBrandingProvider.notifier)
                          .clearBanner(),
                    ),
              icon: const Icon(Icons.restart_alt_outlined),
              label: const Text('Faixa padrão'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Mostrar logo sobre a faixa'),
          subtitle: Text(
            widget.logoSource != null
                ? 'O logo aparece no canto esquerdo da faixa. Desligue se a '
                      'sua arte já traz o logo.'
                : 'Envie um logo acima para ele aparecer na faixa.',
          ),
          value: branding.logoOnBanner,
          onChanged: (value) =>
              ref.read(reportBrandingProvider.notifier).setLogoOnBanner(value),
        ),
        if (widget.logoSource != null && branding.logoOnBanner) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.photo_size_select_large_outlined, size: 18),
              const SizedBox(width: 8),
              Text('Tamanho do logo', style: textTheme.bodyMedium),
              Expanded(
                child: Slider(
                  value: (_dragLogoScale ?? branding.logoScale).clamp(
                    ReportHeaderBand.minLogoScale,
                    ReportHeaderBand.maxLogoScale,
                  ),
                  min: ReportHeaderBand.minLogoScale,
                  max: ReportHeaderBand.maxLogoScale,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _dragLogoScale = value),
                  onChangeEnd: _busy ? null : _applyLogoScale,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _pickBanner() async {
    await _run(() async {
      final result = await ref
          .read(reportBrandingProvider.notifier)
          .updateBanner(ImageSource.gallery);
      _show(result.error ?? result.warning);
    });
  }

  Future<void> _applyFocus(double value) async {
    await _run(() async {
      final result = await ref
          .read(reportBrandingProvider.notifier)
          .adjustBannerFocus(value);
      _show(result.error);
    });
    if (mounted) setState(() => _dragFocus = null);
  }

  Future<void> _applyLogoScale(double value) async {
    await ref.read(reportBrandingProvider.notifier).setLogoScale(value);
    if (mounted) setState(() => _dragLogoScale = null);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _show(userFacingError(e, action: 'Não deu para salvar a faixa'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String? message) {
    if (!mounted || message == null || message.isEmpty) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Prévia da faixa como sai no relatório: arte (ou laranja padrão) com o
/// logo à esquerda, no tamanho [logoScale]. Com [sourcePath], mostra o
/// original no corte [focusY] enquanto o usuário arrasta o ajuste.
class ReportBannerPreview extends StatelessWidget {
  final String? bannerPath;
  final String? sourcePath;
  final double focusY;
  final String? logoSource;
  final double logoScale;

  const ReportBannerPreview({
    super.key,
    required this.bannerPath,
    required this.logoSource,
    this.sourcePath,
    this.focusY = 0.5,
    this.logoScale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final ImageProvider art = sourcePath != null
        ? FileImage(File(sourcePath!))
        : bannerPath != null
        ? FileImage(File(bannerPath!))
        : const AssetImage(RelatorioHtmlRenderer.reportHeaderBannerAsset);
    final logo = logoSource;
    final geometry = ReportHeaderBand.logoGeometry(logoScale);

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: AspectRatio(
        aspectRatio: ReportHeaderBand.aspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final h = constraints.maxHeight;
            final w = constraints.maxWidth;
            return Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  key: const ValueKey('report-banner-art'),
                  image: art,
                  fit: BoxFit.cover,
                  alignment: Alignment(0, focusY.clamp(0.0, 1.0) * 2 - 1),
                  gaplessPlayback: true,
                ),
                if (logo != null)
                  Positioned(
                    left: w * geometry.leftFrac,
                    top: h * geometry.topFrac,
                    height: h * geometry.heightFrac,
                    child: Container(
                      key: const ValueKey('report-banner-logo-badge'),
                      constraints: BoxConstraints(
                        maxWidth: w * geometry.maxWidthFrac,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: w * geometry.padXFrac,
                        vertical: h * geometry.padYFrac,
                      ),
                      child: Image(
                        image: logo.startsWith('http')
                            ? NetworkImage(logo)
                            : FileImage(File(logo)),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
