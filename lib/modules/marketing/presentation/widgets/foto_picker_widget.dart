import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/design/sf_icons.dart';
import '../../../../core/widgets/photo/soloforte_photo_picker_sheet.dart';
import '../../data/services/marketing_photo_service.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';

/// Widget reutilizável de seleção e preview de foto para Marketing Cases.
///
/// Exibe:
///   - Placeholder com ícone + label quando sem foto
///   - Thumbnail da foto selecionada com botão de remover
///   - Loading enquanto faz upload
///   - Erro se upload falhar
///
/// Parâmetros:
///   [label]       Texto do placeholder (ex: 'Foto Principal')
///   [url]         URL atual da foto (null = sem foto)
///   [onChanged]   Callback com a nova URL (null = foto removida)
///   [folder]      Subpasta no bucket (ex: 'resultado', 'avaliacoes')
///   [height]      Altura do bloco de foto
///   [descricao]   Segunda linha do quadro vazio. Com ela, o quadro fica em
///                 destaque: fundo na cor do tema, tracejado e ícone cheio
///   [required]    Se true, destaca em vermelho quando sem foto
class FotoPickerWidget extends StatefulWidget {
  final String label;
  final String? descricao;
  final String? url;
  final void Function(String? url) onChanged;
  final String? folder;
  final double height;
  final bool required;
  final bool includeVegetalInversion;

  const FotoPickerWidget({
    super.key,
    required this.label,
    this.descricao,
    required this.url,
    required this.onChanged,
    this.folder,
    this.height = 160,
    this.required = false,
    this.includeVegetalInversion = false,
  });

  @override
  State<FotoPickerWidget> createState() => _FotoPickerWidgetState();
}

class _FotoPickerWidgetState extends State<FotoPickerWidget> {
  bool _loading = false;

  Future<void> _pick() async {
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.lightImpact();
    setState(() => _loading = true);

    try {
      final service = MarketingPhotoService(Supabase.instance.client);
      String? url;
      if (widget.includeVegetalInversion) {
        String? uploadedUrl;
        await showSoloFortePhotoPicker(
          context: context,
          label: widget.label,
          useRootNavigator: true,
          onPhotoSelected: (path) async {
            if (!context.mounted) return;
            uploadedUrl = await service.uploadPickedPath(
              context: context,
              path: path,
              folder: widget.folder,
            );
          },
        );
        url = uploadedUrl;
      } else {
        url = await service.pickAndUpload(
          context: context,
          folder: widget.folder,
        );
      }

      if (mounted) {
        // 🔧 FIX: Atualizar estado interno primeiro, depois notificar pai (Bug B)
        // Isso garante que quando o pai reconstruir o widget, o loading já está false
        setState(() => _loading = false);

        if (url != null) {
          HapticFeedback.mediumImpact();
          // Notificar o pai após o setState para evitar race condition de rebuild
          widget.onChanged(url);
        }
      }
    } catch (e, st) {
      AppLogger.error(
        'FotoPickerWidget upload error',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível enviar a foto. Tente novamente.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _remove() {
    HapticFeedback.selectionClick();
    showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remover foto?'),
        content: const Text('A foto será removida do case.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Remover'),
          ),
        ],
      ),
    ).then((confirmed) {
      if (confirmed == true) widget.onChanged(null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    final hasPhoto = widget.url != null && widget.url!.isNotEmpty;
    final isEmpty = !hasPhoto && widget.required;
    final bg = v.cardBackground;
    final border = v.cardBorder;
    final radius = v.cardRadius;
    final convite = widget.descricao != null && !hasPhoto && !isEmpty;

    return GestureDetector(
      onTap: hasPhoto || _loading ? null : _pick,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: isEmpty
                ? Colors.red.shade300
                : hasPhoto || convite
                ? Colors.transparent
                : border,
            width: isEmpty ? 1.5 : 1,
          ),
          color: hasPhoto
              ? null
              : convite
              ? Color.alphaBlend(v.iconStroke.withValues(alpha: 0.08), bg)
              : bg,
          boxShadow: hasPhoto || convite ? null : v.cardShadows,
        ),
        foregroundDecoration: convite
            ? _BordaTracejada(
                color: v.iconStroke.withValues(alpha: 0.55),
                radius: radius,
              )
            : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - 1),
          child: _loading
              ? _buildLoading(isIos)
              : hasPhoto
              ? _buildPreview(widget.url!)
              : convite
              ? _buildConvite(v)
              : _buildPlaceholder(isEmpty, isIos),
        ),
      ),
    );
  }

  Widget _buildLoading(bool isIos) {
    final v = SoloForteSheetVisuals.of(context);
    final muted = SoloForteSheetVisuals.of(context).subtitleColor;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: v.isIos ? v.iconStroke : null,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Enviando foto...',
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(String url) {
    // White on photo overlays — intentional contrast on images.
    return Stack(
      fit: StackFit.expand,
      children: [
        // Thumbnail
        CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          progressIndicatorBuilder: (_, __, progress) {
            return Center(
              child: CircularProgressIndicator(
                value: progress.progress,
                strokeWidth: 2,
              ),
            );
          },
          errorWidget: (_, __, ___) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              size: 40,
              color: Colors.grey,
            ),
          ),
        ),

        // Overlay escuro
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.0),
                  Colors.black.withValues(alpha: 0.5),
                ],
              ),
            ),
          ),
        ),

        // Botão remover (canto superior direito)
        Positioned(
          top: 8,
          right: 8,
          child: GestureDetector(
            onTap: _remove,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, color: Colors.white, size: 16),
            ),
          ),
        ),

        // Label + ícone editar (rodapé)
        Positioned(
          bottom: 8,
          left: 12,
          right: 48,
          child: Row(
            children: [
              GestureDetector(
                onTap: _pick,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_outlined, color: Colors.white, size: 12),
                      SizedBox(width: 4),
                      Text(
                        'Trocar',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConvite(SoloForteSheetVisuals v) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: v.ctaBackground,
              shape: BoxShape.circle,
            ),
            child: Icon(SFIcons.camera, size: 24, color: v.ctaText),
          ),
          const SizedBox(height: 10),
          Text(
            widget.label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: v.titleColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            widget.descricao!,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: v.subtitleColor),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceholder(bool isError, bool isIos) {
    final v = SoloForteSheetVisuals.of(context);
    final iconColor = isError ? Colors.red.shade400 : v.subtitleColor;
    final labelColor = isError ? Colors.red.shade400 : v.titleColor;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.photo_camera_outlined, size: 24, color: iconColor),
        const SizedBox(height: 4),
        Text(
          widget.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: labelColor,
          ),
          textAlign: TextAlign.center,
        ),
        if (isError) ...[
          const SizedBox(height: 4),
          Text(
            'Obrigatória',
            style: TextStyle(
              fontSize: 11,
              color: Colors.red.shade400,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

/// Contorno tracejado: lê-se como "espaço para colocar algo aqui".
class _BordaTracejada extends Decoration {
  const _BordaTracejada({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _BordaTracejadaPainter(color, radius);
}

class _BordaTracejadaPainter extends BoxPainter {
  _BordaTracejadaPainter(this.color, this.radius);

  static const _traco = 6.0;
  static const _vao = 4.0;

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final contorno = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (offset & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metrica in contorno.computeMetrics()) {
      for (var d = 0.0; d < metrica.length; d += _traco + _vao) {
        canvas.drawPath(metrica.extractPath(d, d + _traco), paint);
      }
    }
  }
}
