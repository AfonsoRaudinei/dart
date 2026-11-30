import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../../../../../ui/theme/premium/design_tokens.dart';
import '../../domain/occurrence.dart';
import '../../domain/occurrence_photo_paths.dart';
import 'occurrence_photo_gallery.dart';

class OccurrenceDetailPhotoSection extends StatefulWidget {
  final Occurrence occurrence;
  final Color cardBg;
  final double cardRadius;
  final bool isIos;
  final bool isDark;

  /// Baixa as fotos que faltam neste aparelho e devolve quantas chegaram.
  final Future<int> Function(Occurrence occurrence)? downloadMissing;

  const OccurrenceDetailPhotoSection({
    super.key,
    this.downloadMissing,
    required this.occurrence,
    required this.cardBg,
    required this.cardRadius,
    required this.isIos,
    required this.isDark,
  });

  @override
  State<OccurrenceDetailPhotoSection> createState() =>
      _OccurrenceDetailPhotoSectionState();
}

class _OccurrenceDetailPhotoSectionState
    extends State<OccurrenceDetailPhotoSection> {
  /// Muda quando chega foto, para a galeria procurar os arquivos de novo.
  int _arrivals = 0;

  Occurrence get occurrence => widget.occurrence;
  Color get cardBg => widget.cardBg;
  double get cardRadius => widget.cardRadius;
  bool get isIos => widget.isIos;
  bool get isDark => widget.isDark;

  @override
  void initState() {
    super.initState();
    _download();
  }

  @override
  void didUpdateWidget(covariant OccurrenceDetailPhotoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.occurrence.id != occurrence.id) _download();
  }

  Future<void> _download() async {
    final download = widget.downloadMissing;
    if (download == null || allPhotoPaths(occurrence).isEmpty) return;
    try {
      final arrived = await download(occurrence);
      if (!mounted || arrived == 0) return;
      setState(() => _arrivals += arrived);
    } catch (_) {
      // A galeria já mostra as fotos que faltam.
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final photoPaths = allPhotoPaths(occurrence);
    if (photoPaths.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(cardRadius),
          border: isIos ? Border.all(color: v.cardBorder) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fotos',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                color: isIos
                    ? v.subtitleColor
                    : (isDark
                          ? PremiumTokens.textSecondaryDark
                          : context.premiumTextSecondary),
              ),
            ),
            const SizedBox(height: 8),
            OccurrencePhotoGallery(
              key: ValueKey('fotos-${occurrence.id}-$_arrivals'),
              paths: photoPaths,
              captions: parseFotosCaptions(occurrence.fotosCategoriasJson),
              thumbnailSize: 64,
              readOnly: true,
            ),
          ],
        ),
      ),
    );
  }
}
