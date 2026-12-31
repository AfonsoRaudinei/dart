import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import 'package:soloforte_app/core/html_templates/report_footer_band.dart';
import 'package:soloforte_app/core/utils/user_facing_error.dart';
import '../../domain/settings_models.dart';
import '../providers/settings_providers.dart';

/// Rodapé dos relatórios: arte do emissor (ou o padrão branco com o logo
/// dourado e "Baixe o SoloForte") e corte ajustável.
class ReportFooterBannerSection extends ConsumerStatefulWidget {
  final ReportBrandingState branding;

  const ReportFooterBannerSection({super.key, required this.branding});

  @override
  ConsumerState<ReportFooterBannerSection> createState() =>
      _ReportFooterBannerSectionState();
}

class _ReportFooterBannerSectionState
    extends ConsumerState<ReportFooterBannerSection> {
  bool _busy = false;
  double? _dragFocus;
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
  /// mais alta que o rodapé.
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
    final bannerPath = branding.footerBannerPath?.trim();
    final hasBannerFile =
        bannerPath != null &&
        bannerPath.isNotEmpty &&
        File(bannerPath).existsSync();
    final sourcePath = branding.footerBannerSourcePath?.trim();
    final hasSource =
        hasBannerFile &&
        sourcePath != null &&
        sourcePath.isNotEmpty &&
        File(sourcePath).existsSync();
    _measureSource(hasSource ? sourcePath : null);
    final canAdjust =
        hasSource &&
        _sourceAspect != null &&
        _sourceAspect! < ReportFooterBand.aspectRatio - 0.01;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Faixa do rodapé',
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Padrão: faixa fina branca com o logo dourado e "Baixe o '
          'SoloForte", linkando para a loja. Envie sua arte (use '
          '${ReportFooterBand.recommendedWidth} × '
          '${ReportFooterBand.recommendedHeight} px) para mostrá-la acima '
          'dessa faixa — ela continua aparecendo embaixo.',
          style: textTheme.bodySmall?.copyWith(
            color: context.premiumTextSecondary,
          ),
        ),
        const SizedBox(height: 12),
        ReportFooterBannerPreview(
          bannerPath: hasBannerFile ? bannerPath : null,
          sourcePath: _dragFocus != null && hasSource ? sourcePath : null,
          focusY: _dragFocus ?? branding.footerBannerFocusY,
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
                  value: (_dragFocus ?? branding.footerBannerFocusY).clamp(
                    0.0,
                    1.0,
                  ),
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
              onPressed: _busy || !branding.hasCustomFooterBanner
                  ? null
                  : () => _run(
                      () => ref
                          .read(reportBrandingProvider.notifier)
                          .clearFooterBanner(),
                    ),
              icon: const Icon(Icons.restart_alt_outlined),
              label: const Text('Rodapé padrão'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickBanner() async {
    await _run(() async {
      final result = await ref
          .read(reportBrandingProvider.notifier)
          .updateFooterBanner(ImageSource.gallery);
      _show(result.error ?? result.warning);
    });
  }

  Future<void> _applyFocus(double value) async {
    await _run(() async {
      final result = await ref
          .read(reportBrandingProvider.notifier)
          .adjustFooterBannerFocus(value);
      _show(result.error);
    });
    if (mounted) setState(() => _dragFocus = null);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _show(userFacingError(e, action: 'Não deu para salvar o rodapé'));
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

/// Prévia do rodapé como sai no relatório: a faixa fina "Baixe o SoloForte"
/// sempre presente e, quando há arte do emissor, ela entra acima dessa
/// faixa (não no lugar). Com [sourcePath], mostra o original no corte
/// [focusY] enquanto o usuário arrasta o ajuste.
class ReportFooterBannerPreview extends StatelessWidget {
  final String? bannerPath;
  final String? sourcePath;
  final double focusY;

  const ReportFooterBannerPreview({
    super.key,
    required this.bannerPath,
    this.sourcePath,
    this.focusY = 0.5,
  });

  static Widget get _brandStrip => Container(
    key: const ValueKey('report-footer-banner-brand-strip'),
    color: Colors.white,
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset(
          'assets/images/soloforte_logo.png',
          height: 18,
          width: 18,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 6),
        const Text(
          'Baixe o SoloForte',
          style: TextStyle(
            color: Color(0xFF2C5564),
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ImageProvider? art = sourcePath != null
        ? FileImage(File(sourcePath!))
        : bannerPath != null
        ? FileImage(File(bannerPath!))
        : null;

    if (art == null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: _brandStrip,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: ReportFooterBand.aspectRatio,
            child: Image(
              key: const ValueKey('report-footer-banner-art'),
              image: art,
              fit: BoxFit.cover,
              alignment: Alignment(0, focusY.clamp(0.0, 1.0) * 2 - 1),
              gaplessPlayback: true,
            ),
          ),
          _brandStrip,
        ],
      ),
    );
  }
}
