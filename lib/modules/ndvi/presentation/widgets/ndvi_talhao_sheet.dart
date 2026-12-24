import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/constants/layout_constants.dart';
import 'package:soloforte_app/core/ui/sheets/soloforte_sheet.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_colormap.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_providers.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_date_nav_provider.dart';
import 'package:soloforte_app/modules/ndvi/presentation/providers/ndvi_display_mode_provider.dart';
import 'package:soloforte_app/modules/ndvi/presentation/ndvi_refresh.dart';

import 'package:soloforte_app/core/utils/area_display_format.dart';
class NdviTalhaoSheet extends ConsumerWidget {
  final String fieldId;
  final String fieldName;
  final double? areaHa;

  const NdviTalhaoSheet({
    super.key,
    required this.fieldId,
    required this.fieldName,
    this.areaHa,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = SoloForteSheetVisuals.of(context);
    final dateAsync = ref.watch(ndviEnsureCurrentDateProvider(fieldId));
    final refreshing = ref.watch(
      ndviRefreshingFieldsProvider.select((ids) => ids.contains(fieldId)),
    );
    final stale = ref.watch(
      ndviStaleFieldsProvider.select((ids) => ids.contains(fieldId)),
    );
    final ndviAsync = ref.watch(ndviImagesProvider(fieldId));
    final isIos = v.isIos;
    final scheme = Theme.of(context).colorScheme;
    final titleColor = isIos
        ? v.titleColor
        : scheme.onSurface;
    final subtitleColor = isIos
        ? v.subtitleColor
        : scheme.onSurfaceVariant;

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: ndviAsync.when(
                loading: () => const SizedBox(
                  height: 300,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => _ErrorState(
                  onRetry: () => refreshNdviForField(ref, fieldId),
                ),
                data: (images) {
                  if (images.isEmpty) {
                    return _EmptyState(
                      onRefresh: () => refreshNdviForField(ref, fieldId),
                    );
                  }

                  final index = ref.watch(ndviDateIndexProvider(fieldId));
                  final safeIndex = index.clamp(0, images.length - 1);
                  final current = images[safeIndex];
                  final pendingDate =
                      !ndviImageHasRenderableData(current) &&
                      normalizeNdviSource(current.source) != 'unavailable';
                  final modeKey =
                      '$fieldId:${current.id}:${current.imageDate.toIso8601String()}';
                  final displayMode = ref.watch(
                    ndviDisplayModeProvider(modeKey),
                  );

                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      fieldName,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: titleColor,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (areaHa != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '•  ${formatHectares(areaHa!)}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: subtitleColor,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Recarregar imagens',
                              icon: refreshing
                                  ? const SizedBox(
                                      key: Key('ndvi_refreshing'),
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      Icons.refresh_rounded,
                                      color: titleColor,
                                      size: 20,
                                    ),
                              onPressed: refreshing
                                  ? null
                                  : () => refreshNdviForField(ref, fieldId),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _InfoPill(
                              icon: Icons.calendar_today_outlined,
                              label: _formatDate(current.imageDate),
                            ),
                            _InfoPill(
                              icon: Icons.cloud_outlined,
                              label: ndviSourceLabel(current.source),
                            ),
                            if (ndviCloudCoverageLabel(current.cloudCoverage) !=
                                null)
                              _InfoPill(
                                icon: Icons.wb_cloudy_outlined,
                                label: ndviCloudCoverageLabel(
                                  current.cloudCoverage,
                                )!,
                              ),
                            if (ndviShowsTenMeterPixelLabel(current.source))
                              const _InfoPill(
                                icon: Icons.grid_on_outlined,
                                label: 'Pixel 10 m',
                              ),
                            if (ndviLowCoverHint(
                                  current.source,
                                  current.ndviMean,
                                ) !=
                                null)
                              _InfoPill(
                                icon: Icons.grass_outlined,
                                label: ndviLowCoverHint(
                                  current.source,
                                  current.ndviMean,
                                )!,
                              ),
                            _InfoPill(
                              icon: Icons.storage_outlined,
                              label: pendingDate && dateAsync.isLoading
                                  ? 'Baixando'
                                  : _imageStatusLabel(current),
                            ),
                          ],
                        ),

                        if (stale) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Não foi possível atualizar agora. '
                            'Mostrando as imagens salvas.',
                            key: const Key('ndvi_stale_notice'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: subtitleColor),
                          ),
                        ],

                        const SizedBox(height: 12),

                        if (images.length > 1) ...[
                          SizedBox(
                            height: 36,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemBuilder: (context, chipIndex) {
                                final image = images[chipIndex];
                                return ChoiceChip(
                                  label: Text(
                                    ndviDateChipLabel(
                                      image.imageDate,
                                      cloudCoverage: image.cloudCoverage,
                                    ),
                                  ),
                                  selected: chipIndex == safeIndex,
                                  onSelected: (_) {
                                    ref
                                            .read(
                                              ndviDateIndexProvider(
                                                fieldId,
                                              ).notifier,
                                            )
                                            .state =
                                        chipIndex;
                                  },
                                );
                              },
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 8),
                              itemCount: images.length,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        if (ndviPreviewDisclaimer(
                              current.source,
                              sentinelDegradedReason:
                                  current.sentinelDegradedReason,
                            ) !=
                            null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              ndviPreviewDisclaimer(
                                current.source,
                                sentinelDegradedReason:
                                    current.sentinelDegradedReason,
                              )!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          if (normalizeNdviSource(current.source) ==
                                  'unavailable' ||
                              !ndviImageHasRenderableData(current)) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () =>
                                    refreshNdviForField(ref, fieldId),
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Atualizar NDVI'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                        ],

                        if (ndviSupportsGreenMask(current.source)) ...[
                          SegmentedButton<NdviDisplayMode>(
                            segments: const [
                              ButtonSegment(
                                value: NdviDisplayMode.color,
                                icon: Icon(Icons.palette_outlined),
                                label: Text('NDVI'),
                              ),
                              ButtonSegment(
                                value: NdviDisplayMode.greenMask,
                                icon: Icon(Icons.filter_b_and_w_outlined),
                                label: Text('Máscara verde'),
                              ),
                            ],
                            selected: {displayMode},
                            onSelectionChanged: (selection) {
                              ref
                                  .read(ndviDisplayModeProvider(modeKey).notifier)
                                  .state = selection
                                  .first;
                            },
                          ),
                          const SizedBox(height: 12),
                        ],

                        // Imagem
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            height: 200,
                            width: double.infinity,
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: pendingDate
                                      ? _PendingDate(
                                          status: dateAsync,
                                          onRetry: () => ref.invalidate(
                                            ndviEnsureCurrentDateProvider(
                                              fieldId,
                                            ),
                                          ),
                                        )
                                      : _buildImage(ref, current, displayMode),
                                ),
                                Positioned(
                                  top: 12,
                                  left: 12,
                                  child: _ModeBadge(displayMode: displayMode),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Preview RGB não é NDVI: as classes não valem para ele.
                        if (ndviIsColormapSource(current.source)) ...[
                          const SizedBox(height: 12),
                          _NdviLegend(
                            displayMode: displayMode,
                            refined: ndviIsRefinedSource(current.source),
                          ),
                        ],

                        const SizedBox(height: 16),

                        // Navegação
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: safeIndex < images.length - 1
                                  ? () =>
                                        ref
                                                .read(
                                                  ndviDateIndexProvider(
                                                    fieldId,
                                                  ).notifier,
                                                )
                                                .state =
                                            safeIndex + 1
                                  : null,
                              icon: Icon(
                                Icons.chevron_left_rounded,
                                color: titleColor,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Text(
                                '${safeIndex + 1} de ${images.length} imagens',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: titleColor,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: safeIndex > 0
                                  ? () =>
                                        ref
                                                .read(
                                                  ndviDateIndexProvider(
                                                    fieldId,
                                                  ).notifier,
                                                )
                                                .state =
                                            safeIndex - 1
                                  : null,
                              icon: Icon(
                                Icons.chevron_right_rounded,
                                color: titleColor,
                              ),
                            ),
                          ],
                        ),

                        if (ndviImageHasMeasuredStats(current)) ...[
                          const SizedBox(height: 12),
                          Text(
                            'NDVI médio: ${current.ndviMean.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: titleColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mín: ${current.ndviMin.toStringAsFixed(2)}   '
                            'Máx: ${current.ndviMax.toStringAsFixed(2)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: subtitleColor),
                          ),
                        ],

                        const SizedBox(height: kFabSafeArea),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildImage(
    WidgetRef ref,
    NdviImage current,
    NdviDisplayMode displayMode,
  ) {
    if (displayMode == NdviDisplayMode.greenMask &&
        ndviSupportsGreenMask(current.source)) {
      return _buildGreenMaskImage(ref, current);
    }

    if (current.localPath != null) {
      final file = File(current.localPath!);
      if (file.existsSync()) {
        return Image.file(file, fit: BoxFit.cover);
      }
    }

    if (current.imageUrl != null) {
      return CachedNetworkImage(
        imageUrl: current.imageUrl!,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => const _ImageUnavailable(),
        placeholder: (_, __) =>
            const Center(child: CircularProgressIndicator()),
      );
    }

    return const _ImageUnavailable();
  }

  Widget _buildGreenMaskImage(WidgetRef ref, NdviImage current) {
    final localPath = current.localPath;
    if (localPath == null || localPath.isEmpty) {
      return const _MaskUnavailable();
    }

    final refined = ndviIsRefinedSource(current.source);
    final maskAsync = ref.watch(
      ndviGreenMaskBytesProvider((path: localPath, refined: refined)),
    );
    return maskAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const _MaskUnavailable(),
      data: (bytes) => bytes == null
          ? const _MaskUnavailable()
          : Image.memory(bytes, fit: BoxFit.cover),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  String _imageStatusLabel(NdviImage image) {
    if (image.localPath != null && image.localPath!.isNotEmpty) {
      return 'Cache local';
    }
    if (image.imageUrl != null && image.imageUrl!.isNotEmpty) {
      return 'Online';
    }
    return 'Indisponivel';
  }
}

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorState({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final textColor = v.isIos ? v.titleColor : null;
    final accent = v.isIos ? v.iconStroke : null;
    return SizedBox(
      height: 300,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            'Erro ao carregar imagens NDVI',
            style: TextStyle(color: textColor),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text('Tentar novamente', style: TextStyle(color: accent)),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    return SizedBox(
      height: 220,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Nenhuma imagem disponível para este talhão',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isIos
                  ? v.subtitleColor
                  : Colors.grey,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Atualizar NDVI'),
          ),
        ],
      ),
    );
  }
}

class _MaskUnavailable extends StatelessWidget {
  const _MaskUnavailable();

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Center(
      child: Icon(
        Icons.filter_b_and_w_outlined,
        color: v.iconStroke,
        size: 48,
      ),
    );
  }
}

class _ImageUnavailable extends StatelessWidget {
  const _ImageUnavailable();

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Center(
      child: Icon(
        Icons.satellite_alt_outlined,
        color: v.iconStroke,
        size: 48,
      ),
    );
  }
}

/// Data listada pelo satélite cuja imagem ainda não está no aparelho.
class _PendingDate extends StatelessWidget {
  const _PendingDate({required this.status, required this.onRetry});

  final AsyncValue<NdviImage?> status;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: v.isIos ? v.titleColor : null,
    );
    if (status.isLoading) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text('Baixando a imagem desta data…', style: textStyle),
        ],
      );
    }

    final message = status.hasError
        ? 'Não foi possível baixar esta data. Verifique a conexão.'
        : ndviDegradedReasonLabel(
                status.valueOrNull?.sentinelDegradedReason,
              ) ??
              'Imagem indisponível nesta data.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 44, 16, 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            message,
            key: const Key('ndvi_date_error'),
            textAlign: TextAlign.center,
            style: textStyle,
          ),
          TextButton(
            key: const Key('ndvi_date_retry'),
            onPressed: onRetry,
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: isIos
            ? v.cardBackground
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(
          v.cardRadius,
        ),
        border: Border.all(
          color: isIos
              ? v.cardBorder
              : scheme.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: isIos ? v.iconStroke : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: isIos ? v.titleColor : scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeBadge extends StatelessWidget {
  final NdviDisplayMode displayMode;

  const _ModeBadge({required this.displayMode});

  @override
  Widget build(BuildContext context) {
    final isMask = displayMode == NdviDisplayMode.greenMask;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        isMask ? 'Modo: Mascara verde' : 'Modo: NDVI',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _NdviLegend extends ConsumerWidget {
  final NdviDisplayMode displayMode;
  final bool refined;

  const _NdviLegend({required this.displayMode, required this.refined});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(mapNdviSpectralIndexProvider);
    final legendRefined = refined && index == NdviSpectralIndex.ndvi;
    final classes = ndviSpectralColormapClasses(index, refined: legendRefined);
    final items = displayMode == NdviDisplayMode.greenMask
        ? const [
            _LegendItem(color: Colors.white, label: 'Vegetacao'),
            _LegendItem(color: Colors.black, label: 'Nao vegetacao'),
          ]
        : [
            for (final item in classes)
              _LegendItem(
                color: Color(item.colorArgb(refined: legendRefined)),
                label: '${item.label} (${item.range})',
              ),
          ];

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        for (final item in items) _LegendChip(item: item),
        const _LegendChip(
          item: _LegendItem(
            color: Colors.transparent,
            label: kNdviCloudLegendLabel,
          ),
        ),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  final _LegendItem item;

  const _LegendChip({required this.item});

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: item.color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: soloForteSheetIsIos(context)
                  ? v.cardBorder
                  : Colors.white24,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          item.label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: soloForteSheetIsIos(context)
                ? v.subtitleColor
                : null,
          ),
        ),
      ],
    );
  }
}

class _LegendItem {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});
}
