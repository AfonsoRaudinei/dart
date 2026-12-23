import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../contracts/i_drawing_visible_field_resolver_provider.dart';
import '../contracts/ndvi_spectral_index.dart';
import '../contracts/i_ndvi_field_cache_retarget_provider.dart';
import '../contracts/i_ndvi_latest_lookup_provider.dart';
import '../contracts/ndvi_latest_summary.dart';
import '../utils/ndvi_civil_date.dart';

/// Talhão cujo raster NDVI deve cobrir o polígono no mapa. Sessão apenas.
final mapNdviOverlayFieldIdProvider = StateProvider<String?>((ref) => null);

/// Índice espectral ativo no overlay do mapa (NDVI, NDRE, NDMI).
final mapNdviSpectralIndexProvider = StateProvider<NdviSpectralIndex>(
  (ref) => NdviSpectralIndex.ndvi,
);

/// Talhão cuja subfileira de índice espectral (NDVI|NDRE|NDMI) está aberta.
final mapNdviToolbarExpandedFieldIdProvider = StateProvider<String?>(
  (ref) => null,
);

/// Data NDVI pedida no mapa para um talhão. Sessão, sem autoDispose.
/// Vale só enquanto [fieldId] for o talhão do overlay; null = última imagem.
class MapNdviDateSelection {
  const MapNdviDateSelection({required this.fieldId, required this.dateKey});

  final String fieldId;

  /// `yyyy-MM-dd`, o mesmo formato de `ndviImageDateKey`.
  final String dateKey;

  @override
  bool operator ==(Object other) {
    return other is MapNdviDateSelection &&
        other.fieldId == fieldId &&
        other.dateKey == dateKey;
  }

  @override
  int get hashCode => Object.hash(fieldId, dateKey);
}

class MapNdviSelectedDateNotifier extends Notifier<MapNdviDateSelection?> {
  @override
  MapNdviDateSelection? build() {
    ref.watch(mapNdviOverlayFieldIdProvider);
    return null;
  }

  void select(MapNdviDateSelection? value) => state = value;
}

final mapNdviSelectedDateProvider =
    NotifierProvider<MapNdviSelectedDateNotifier, MapNdviDateSelection?>(
      MapNdviSelectedDateNotifier.new,
    );

/// Último raster que cobriu o polígono, para manter a imagem se a data nova falhar.
class MapNdviRetainedSummary {
  const MapNdviRetainedSummary({
    required this.fieldId,
    required this.spectralIndex,
    required this.summary,
  });

  final String fieldId;
  final NdviSpectralIndex spectralIndex;
  final NdviLatestSummary summary;
}

class MapNdviRetainedSummaryNotifier extends Notifier<MapNdviRetainedSummary?> {
  @override
  MapNdviRetainedSummary? build() {
    ref.watch(mapNdviOverlayFieldIdProvider);
    ref.watch(mapNdviSpectralIndexProvider);
    return null;
  }

  void keep(MapNdviRetainedSummary? value) => state = value;
}

final mapNdviRetainedSummaryProvider =
    NotifierProvider<MapNdviRetainedSummaryNotifier, MapNdviRetainedSummary?>(
      MapNdviRetainedSummaryNotifier.new,
    );

/// Falha ao materializar a data pedida. A UI reusa o texto do sheet de histórico.
class MapNdviDateError {
  const MapNdviDateError({required this.fieldId, required this.dateKey});

  final String fieldId;
  final String dateKey;

  @override
  bool operator ==(Object other) {
    return other is MapNdviDateError &&
        other.fieldId == fieldId &&
        other.dateKey == dateKey;
  }

  @override
  int get hashCode => Object.hash(fieldId, dateKey);
}

class MapNdviOverlayDateErrorNotifier extends Notifier<MapNdviDateError?> {
  @override
  MapNdviDateError? build() {
    ref.watch(mapNdviOverlayFieldIdProvider);
    return null;
  }

  void report(MapNdviDateError? value) => state = value;
}

final mapNdviOverlayDateErrorProvider =
    NotifierProvider<MapNdviOverlayDateErrorNotifier, MapNdviDateError?>(
      MapNdviOverlayDateErrorNotifier.new,
    );

/// Imagem NDVI do talhão no overlay. Sem data escolhida, é a última.
/// Com data, pede essa imagem; se falhar e já houver raster, mantém o anterior.
final mapNdviOverlaySummaryProvider = FutureProvider<NdviLatestSummary?>((
  ref,
) async {
  final rawFieldId = ref.watch(mapNdviOverlayFieldIdProvider);
  final selection = ref.watch(mapNdviSelectedDateProvider);
  final spectralIndex = ref.watch(mapNdviSpectralIndexProvider);
  final lookup = ref.watch(ndviLatestLookupProvider);
  final resolver = ref.watch(drawingVisibleFieldResolverProvider);

  if (rawFieldId == null || rawFieldId.isEmpty) return null;

  final resolvedFieldId =
      await resolver.resolveVisibleFieldId(rawFieldId) ?? rawFieldId;
  if (resolvedFieldId != rawFieldId) {
    await ref
        .read(ndviFieldCacheRetargetProvider)
        .retargetFieldCache(rawFieldId, resolvedFieldId);
    if (ref.read(mapNdviToolbarExpandedFieldIdProvider) == rawFieldId) {
      ref.read(mapNdviToolbarExpandedFieldIdProvider.notifier).state =
          resolvedFieldId;
    }
    if (ref.read(mapNdviOverlayFieldIdProvider) == rawFieldId) {
      ref.read(mapNdviOverlayFieldIdProvider.notifier).state = resolvedFieldId;
    }
  }
  final fieldId = resolvedFieldId;

  final dateKey = selection != null &&
          (selection.fieldId == fieldId || selection.fieldId == rawFieldId)
      ? selection.dateKey
      : null;

  try {
    final summary = await lookup.getLatest(
      fieldId,
      imageDate: dateKey,
      spectralIndex: spectralIndex,
    );
    if (!_mapNdviRequestStillCurrent(ref, fieldId, dateKey, spectralIndex)) {
      return _overlaySummaryIfSuperseded(ref, fieldId);
    }
    final covers = mapNdviSummaryCoversField(summary);
    if (covers && summary != null) {
      final actualKey = ndviImageDateKey(summary.imageDate);
      if (dateKey != null && actualKey != dateKey) {
        ref
            .read(mapNdviSelectedDateProvider.notifier)
            .select(MapNdviDateSelection(fieldId: fieldId, dateKey: actualKey));
      }
      ref
          .read(mapNdviRetainedSummaryProvider.notifier)
          .keep(
            MapNdviRetainedSummary(
              fieldId: fieldId,
              spectralIndex: spectralIndex,
              summary: summary,
            ),
          );
      ref.read(mapNdviOverlayDateErrorProvider.notifier).report(null);
      return summary;
    }

    if (dateKey != null) {
      final retained = ref.read(mapNdviRetainedSummaryProvider);
      final error = MapNdviDateError(fieldId: fieldId, dateKey: dateKey);
      ref.read(mapNdviOverlayDateErrorProvider.notifier).report(error);
      if (retained != null &&
          retained.fieldId == fieldId &&
          retained.spectralIndex == spectralIndex) {
        return retained.summary;
      }
    }
    return summary;
  } catch (_) {
    if (!_mapNdviRequestStillCurrent(ref, fieldId, dateKey, spectralIndex)) {
      return _overlaySummaryIfSuperseded(ref, fieldId);
    }
    if (dateKey != null) {
      final retained = ref.read(mapNdviRetainedSummaryProvider);
      if (retained != null &&
          retained.fieldId == fieldId &&
          retained.spectralIndex == spectralIndex) {
        ref
            .read(mapNdviOverlayDateErrorProvider.notifier)
            .report(MapNdviDateError(fieldId: fieldId, dateKey: dateKey));
        return retained.summary;
      }
    }
    rethrow;
  }
});

/// Requisição obsoleta: não aplica raster/stats do índice antigo; mantém o atual.
NdviLatestSummary? _overlaySummaryIfSuperseded(Ref ref, String fieldId) {
  final retained = ref.read(mapNdviRetainedSummaryProvider);
  final currentIndex = ref.read(mapNdviSpectralIndexProvider);
  if (retained != null &&
      retained.fieldId == fieldId &&
      retained.spectralIndex == currentIndex) {
    return retained.summary;
  }
  return null;
}

bool _mapNdviRequestStillCurrent(
  Ref ref,
  String fieldId,
  String? dateKey,
  NdviSpectralIndex spectralIndex,
) {
  final overlayId = ref.read(mapNdviOverlayFieldIdProvider);
  if (overlayId == null || overlayId.isEmpty) return false;
  if (overlayId != fieldId) return false;
  if (ref.read(mapNdviSpectralIndexProvider) != spectralIndex) return false;
  final selection = ref.read(mapNdviSelectedDateProvider);
  final currentKey = selection != null && selection.fieldId == fieldId
      ? selection.dateKey
      : null;
  return currentKey == dateKey;
}

/// Colormap com arquivo local existente ou URL. Preview RGB não cobre o mapa.
bool mapNdviSummaryCoversField(NdviLatestSummary? summary) {
  if (summary == null || !summary.isColormap) return false;
  final path = summary.localPath;
  if (path != null && path.isNotEmpty && File(path).existsSync()) return true;
  final url = summary.imageUrl?.trim();
  return url != null && url.isNotEmpty;
}
