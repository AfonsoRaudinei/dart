import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'package:soloforte_app/core/ui/keyboard_dismiss.dart';
import 'package:soloforte_app/core/utils/user_facing_error.dart';
import '../providers/settings_providers.dart';

class ReportBrandingScreen extends ConsumerStatefulWidget {
  const ReportBrandingScreen({super.key});

  @override
  ConsumerState<ReportBrandingScreen> createState() =>
      _ReportBrandingScreenState();
}

class _ReportBrandingScreenState extends ConsumerState<ReportBrandingScreen> {
  late final TextEditingController _brandNameController;

  // Rascunho: nada daqui é gravado antes de tocar em Salvar.
  bool _nameEdited = false;
  String? _pickedLogoPath;
  bool _removeLogo = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _brandNameController = TextEditingController(text: _savedName());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(reportBrandingProvider.notifier);
      notifier.reloadLocal();
      unawaited(notifier.refreshRemote());
    });
  }

  @override
  void dispose() {
    SoloforteKeyboardDismiss.dismiss();
    _brandNameController.dispose();
    super.dispose();
  }

  String _savedName() =>
      ref.read(reportBrandingProvider).brandName?.trim() ?? '';

  @override
  Widget build(BuildContext context) {
    ref.listen(reportBrandingProvider, (_, next) {
      if (_nameEdited) return;
      final name = next.brandName?.trim() ?? '';
      if (_brandNameController.text.trim() != name) {
        _brandNameController.text = name;
      }
    });

    final saved = ref.watch(reportBrandingProvider);
    final savedName = saved.brandName?.trim() ?? '';
    final savedHasLogo =
        saved.hasCustomLogo || (saved.remoteUrl?.trim().isNotEmpty ?? false);
    final keepsSavedLogo = !_removeLogo && savedHasLogo;
    final draftName = _brandNameController.text.trim();
    final draftLogoPath =
        _pickedLogoPath ?? (_removeLogo ? null : saved.logoPath?.trim());
    final previewLogoPath =
        draftLogoPath != null &&
            draftLogoPath.isNotEmpty &&
            File(draftLogoPath).existsSync()
        ? draftLogoPath
        : null;
    final hasDraftLogo = _pickedLogoPath != null || keepsSavedLogo;
    final customized = draftName.isNotEmpty || hasDraftLogo;
    final dirty =
        draftName != savedName ||
        _pickedLogoPath != null ||
        (_removeLogo && savedHasLogo);

    return Scaffold(
      backgroundColor: context.premiumBackground,
      appBar: AppBar(
        backgroundColor: context.premiumBackground,
        surfaceTintColor: Colors.transparent,
        title: const Text('Meu Logo'),
      ),
      body: SoloforteKeyboardDismiss(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            kFabSafeArea + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _PreviewCard(
              displayName: customized ? draftName : 'SoloForte',
              logoPath: previewLogoPath,
              customized: customized,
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
                setState(() => _nameEdited = value.trim() != _savedName());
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
              'Use PNG ou JPG, até 2 MB. Seu nome e seu logo aparecem no cabeçalho dos relatórios, e o logo também no login. O rodapé continua com a marca SoloForte.',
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
                  onPressed: customized ? _useDefaultBranding : null,
                  icon: const Icon(Icons.restart_alt_outlined),
                  label: const Text('Padrão SoloForte'),
                ),
              ],
            ),
            if (hasDraftLogo) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => setState(() {
                  _pickedLogoPath = null;
                  _removeLogo = true;
                }),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remover logo'),
              ),
            ],
            const SizedBox(height: 24),
            if (dirty) ...[
              Text(
                'Você tem alterações não salvas.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.premiumTextSecondary,
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: dirty && !_saving ? _save : null,
                child: const Text('Salvar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _useDefaultBranding() {
    setState(() {
      _brandNameController.clear();
      _nameEdited = _savedName().isNotEmpty;
      _pickedLogoPath = null;
      _removeLogo = true;
    });
  }

  Future<void> _save() async {
    SoloforteKeyboardDismiss.dismiss();
    setState(() => _saving = true);
    try {
      await ref
          .read(reportBrandingProvider.notifier)
          .save(
            brandName: _brandNameController.text,
            newLogoPath: _pickedLogoPath,
            removeLogo: _removeLogo,
          );
      if (!mounted) return;
      setState(() {
        _nameEdited = false;
        _pickedLogoPath = null;
        _removeLogo = false;
        _brandNameController.text = _savedName();
      });
      _showMessage('Salvo. Já vale para o login e os próximos relatórios.');
    } catch (e) {
      if (!mounted) return;
      _showMessage(userFacingError(e, action: 'Não deu para salvar'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickLogo(ImageSource source) async {
    try {
      final result = await ref
          .read(reportBrandingProvider.notifier)
          .pickLogo(source);
      if (!mounted) return;
      if (result.path != null) {
        setState(() {
          _pickedLogoPath = result.path;
          _removeLogo = false;
        });
      }
      final message = result.error ?? result.warning;
      if (message != null && message.isNotEmpty) _showMessage(message);
    } catch (e) {
      if (!mounted) return;
      _showMessage(userFacingError(e, action: 'Não deu para abrir o logo'));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PreviewCard extends StatelessWidget {
  final String displayName;
  final String? logoPath;
  final bool customized;

  const _PreviewCard({
    required this.displayName,
    required this.logoPath,
    required this.customized,
  });

  @override
  Widget build(BuildContext context) {
    // Como no relatório: só aparece o que o usuário preencheu.
    final DecorationImage? issuerImage = logoPath != null
        ? DecorationImage(
            image: FileImage(File(logoPath!)),
            fit: BoxFit.contain,
          )
        : customized
        ? null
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
              if (issuerImage != null) ...[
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
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (displayName.isNotEmpty) ...[
                      Text(
                        displayName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                    ],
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
