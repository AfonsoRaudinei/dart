import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/ndvi_spectral_index.dart';
import '../../../core/state/map_ndvi_overlay.dart';
import '../../../modules/ndvi/presentation/providers/ndvi_providers.dart';

const mapTalhaoSpectralIndexRowHeight = 48.0;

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

    return SizedBox(
      width: barWidth,
      height: mapTalhaoSpectralIndexRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            for (final item in _indices) ...[
              Expanded(
                child: _SpectralIndexPill(
                  key: Key('map_talhao_ndvi_index_${item.index.wire}'),
                  label: item.label,
                  selected: selected == item.index,
                  onTap: selected == item.index
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          ref.read(mapNdviSpectralIndexProvider.notifier).state =
                              item.index;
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
    );
  }
}

class _SpectralIndexPill extends StatelessWidget {
  const _SpectralIndexPill({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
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

    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: content,
      ),
    );
  }
}