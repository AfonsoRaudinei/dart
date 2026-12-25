import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/ndvi_spectral_index.dart';
import '../../../core/state/map_ndvi_overlay.dart';
import '../../../modules/ndvi/presentation/providers/ndvi_providers.dart';

const mapTalhaoSpectralIndexRowHeight = 76.0;

/// Legenda curta do índice espectral selecionado na toolbar do talhão.
String ndviSpectralIndexCaption(NdviSpectralIndex index) {
  switch (index) {
    case NdviSpectralIndex.ndvi:
      return 'NDVI mede vigor e verde da vegetação';
    case NdviSpectralIndex.ndre:
      return 'NDRE foca em clorofila e estresse precoce';
    case NdviSpectralIndex.ndmi:
      return 'NDMI avalia o conteúdo de água na copa';
  }
}

/// Subfileira NDVI | NDRE | NDMI da toolbar de talhão selecionado.
class MapTalhaoSpectralIndexRow extends ConsumerWidget {
  const MapTalhaoSpectralIndexRow({super.key, required this.barWidth});

  final double barWidth;

  static const _indices = <({NdviSpectralIndex index, String label})>[
    (index: NdviSpectralIndex.ndvi, label: 'NDVI'),
    (index: NdviSpectralIndex.ndre, label: 'NDRE'),
    (index: NdviSpectralIndex.ndmi, label: 'NDMI'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(mapNdviSpectralIndexProvider);
    final fieldId = ref.watch(mapNdviOverlayFieldIdProvider);
    final caption = ndviSpectralIndexCaption(selected);

    return SizedBox(
      width: barWidth,
      height: mapTalhaoSpectralIndexRowHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  for (final item in _indices) ...[
                    Expanded(
                      child: _SpectralIndexPill(
                        key: Key('map_talhao_ndvi_index_${item.index.wire}'),
                        label: item.label,
                        caption: ndviSpectralIndexCaption(item.index),
                        selected: selected == item.index,
                        onTap: selected == item.index
                            ? null
                            : () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(mapNdviSpectralIndexProvider.notifier)
                                    .state = item
                                    .index;
                                ref.invalidate(mapNdviOverlaySummaryProvider);
                                if (fieldId != null && fieldId.isNotEmpty) {
                                  ref.invalidate(ndviImagesProvider(fieldId));
                                }
                              },
                      ),
                    ),
                    if (item != _indices.last) const SizedBox(width: 4),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 26,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: MediaQuery.textScalerOf(context).clamp(
                      maxScaleFactor: 1.15,
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      caption,
                      key: const Key('map_talhao_ndvi_index_caption'),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF55555A),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        height: 1.15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpectralIndexPill extends StatelessWidget {
  const _SpectralIndexPill({
    super.key,
    required this.label,
    required this.caption,
    required this.selected,
    this.onTap,
  });

  final String label;
  final String caption;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = selected ? const Color(0xFF1D1D1F) : const Color(0xFFE8E8ED);
    final onFill = selected ? const Color(0xFFFFFFFF) : const Color(0xFF1D1D1F);
    final content = Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? const Color(0xFF1D1D1F) : const Color(0x00000000),
          width: selected ? 2 : 0,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: onFill,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      hint: caption,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}
