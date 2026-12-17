import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/i_ndvi_repository.dart';
import 'dart:io';

import 'package:soloforte_app/modules/ndvi/data/processing/ndvi_colormap_stats_processor.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';

class NdviRepositoryImpl implements INdviRepository {
  final NdviLocalDatasource _local;
  final NdviRemoteDatasource _remote;
  final IFieldLookup _fieldLookup;
  final NdviCachePolicy _cachePolicy;
  final bool Function() _isRefinedEnabled;

  /// Evita repetir `source: sentinel` para o mesmo Preview RGB nesta sessão.
  final Set<String> _sentinelRetried = {};

  NdviRepositoryImpl(
    this._local,
    this._remote,
    this._fieldLookup, {
    NdviCachePolicy? cachePolicy,
    bool Function()? isRefinedEnabled,
  }) : _cachePolicy = cachePolicy ?? _NoOpNdviCachePolicy(),
       _isRefinedEnabled = isRefinedEnabled ?? (() => false);

  String _fingerprint(FieldSummary summary) =>
      ndviOriginFingerprintWithTier(summary, _isRefinedEnabled());

  /// Quantas das datas mais novas sem PNG o "último" tenta materializar antes
  /// de aceitar uma cena mais antiga.
  static const int _kLatestLazyAttempts = 3;

  @override
  Future<NdviImage?> getLatestByFieldId(String fieldId) async {
    final images = await getByFieldId(fieldId);
    if (images.isEmpty) return null;

    // `images` vem da mais nova para a mais antiga. Data nova sem PNG (stub)
    // é materializada antes de cair numa cena velha que já tem arquivo.
    var attempts = 0;
    for (final image in images) {
      if (ndviImageHasRenderableData(image)) {
        if (ndviIsColormapSource(image.source)) return image;
        continue;
      }
      if (normalizeNdviSource(image.source) == 'unavailable') continue;
      if (attempts >= _kLatestLazyAttempts) break;
      attempts++;
      NdviImage? ensured;
      try {
        ensured = await ensureImageForDate(
          fieldId,
          ndviImageDateKey(image.imageDate),
        );
      } catch (e) {
        // Sem rede/5xx: segue para a cena antiga com PNG (fallback offline).
        AppLogger.warning(
          'NDVI latest: falha ao materializar ${image.imageDate} fieldId=$fieldId: $e',
          tag: 'NDVI.Repository',
        );
        continue;
      }
      if (ensured != null &&
          ndviImageHasRenderableData(ensured) &&
          ndviIsColormapSource(ensured.source)) {
        return ensured;
      }
    }

    for (final image in images) {
      if (ndviImageHasRenderableData(image)) return image;
    }
    return images.first;
  }

  @override
  Future<List<NdviImage>> getByFieldId(String fieldId) async {
    return _normalizeIndex(await _loadIndex(fieldId));
  }

  /// Uma entrada por dia civil (linhas legadas em ISO duplicavam o dia) e
  /// ordem pela data, não pela string gravada.
  List<NdviImage> _normalizeIndex(List<NdviImage> images) {
    int rank(NdviImage image) {
      if (ndviImageHasRenderableData(image) &&
          ndviIsColormapSource(image.source)) {
        return 3;
      }
      if (ndviImageHasRenderableData(image)) return 2;
      if (normalizeNdviSource(image.source) == 'unavailable') return 0;
      return 1;
    }

    final byDay = <String, NdviImage>{};
    for (final image in images) {
      final key = ndviImageDateKey(image.imageDate);
      final current = byDay[key];
      if (current == null || rank(image) > rank(current)) {
        byDay[key] = image;
      }
    }
    return byDay.values.toList()
      ..sort((a, b) => b.imageDate.compareTo(a.imageDate));
  }

  Future<List<NdviImage>> _loadIndex(String fieldId) async {
    final summary = await _fieldLookup.findById(fieldId);
    final fingerprint =
        summary != null ? _fingerprint(summary) : '';

    final cached = await _local.getAll(fieldId);
    if (cached.isNotEmpty &&
        !await _cachePolicy.shouldInvalidate(fieldId, fingerprint)) {
      AppLogger.debug(
        'NDVI cache hit fieldId=$fieldId count=${cached.length}',
        tag: 'NDVI.Repository',
      );
      final entities = cached.map((model) => model.toEntity()).toList();
      return _enrichAllStats(
        await _replacePlanetPreview(fieldId, summary, entities),
      );
    }

    if (cached.isNotEmpty) {
      AppLogger.debug(
        'NDVI cache invalidado fieldId=$fieldId',
        tag: 'NDVI.Repository',
      );
      await _local.deleteAll(fieldId);
      await _cachePolicy.clear(fieldId);
    }

    return _refreshIndex(fieldId, summary);
  }

  @override
  Future<NdviImage?> ensureImageForDate(
    String fieldId,
    String imageDate,
  ) async {
    final cached = await _local.getByFieldIdAndDate(fieldId, imageDate);
    if (cached != null &&
        normalizeNdviSource(cached.source) == 'unavailable') {
      return cached.toEntity();
    }
    if (cached != null &&
        ndviModelHasRenderableData(cached) &&
        ndviIsColormapSource(cached.source)) {
      return cached.toEntity();
    }

    final summary = await _fieldLookup.findById(fieldId);
    if (summary == null || (summary.bbox == null && summary.geometry == null)) {
      AppLogger.warning(
        'NDVI indisponivel: talhao sem bbox/geometry fieldId=$fieldId',
        tag: 'NDVI.Repository',
      );
      return cached?.toEntity();
    }

    if (cached != null && ndviModelHasRenderableData(cached)) {
      final replacement = await _fetchSentinelForDate(
        fieldId: fieldId,
        summary: summary,
        dateKey: imageDate,
      );
      return replacement ?? cached.toEntity();
    }

    AppLogger.debug(
      'NDVI lazy fetch fieldId=$fieldId date=$imageDate',
      tag: 'NDVI.Repository',
    );

    final result = await _remote.fetchNdvi(
      fieldId: fieldId,
      bbox: summary.bbox,
      geometry: summary.geometry,
      date: imageDate,
    );
    if (result?.image == null) {
      final reason = result?.degradedReason?.trim();
      if (reason == null || reason.isEmpty) return cached?.toEntity();
      final failure = _unavailableImage(
        fieldId: fieldId,
        degradedReason: reason,
        dateKey: imageDate,
      );
      await _local.save(failure);
      return failure;
    }

    final image = result!.image!.toEntity();
    await _local.save(image);
    return image;
  }

  /// Preview RGB fica no disco, mas não cobre o mapa. Pede Sentinel e grava
  /// o PNG no mesmo `Documents/ndvi`.
  Future<List<NdviImage>> _replacePlanetPreview(
    String fieldId,
    FieldSummary? summary,
    List<NdviImage> images,
  ) async {
    if (images.isEmpty ||
        summary == null ||
        (summary.bbox == null && summary.geometry == null)) {
      return images;
    }

    final latest = _firstRenderable(images);
    if (ndviIsColormapSource(latest.source)) return images;
    if (!ndviImageHasRenderableData(latest) &&
        latest.sentinelDegradedReason != null) {
      return images;
    }

    final dateKey = ndviImageDateKey(latest.imageDate);
    final image = await _fetchSentinelForDate(
      fieldId: fieldId,
      summary: summary,
      dateKey: dateKey,
    );
    if (image == null) return images;

    final kept = [
      for (final item in images)
        if (ndviImageDateKey(item.imageDate) != dateKey) item,
    ];
    kept.add(image);
    kept.sort((a, b) => b.imageDate.compareTo(a.imageDate));
    return kept;
  }

  Future<NdviImage?> _fetchSentinelForDate({
    required String fieldId,
    required FieldSummary summary,
    required String dateKey,
  }) async {
    final attemptKey = '$fieldId|$dateKey';
    if (_sentinelRetried.contains(attemptKey)) return null;
    _sentinelRetried.add(attemptKey);

    try {
      final result = await _remote.fetchNdvi(
        fieldId: fieldId,
        bbox: summary.bbox,
        geometry: summary.geometry,
        date: dateKey,
        source: 'sentinel',
      );
      final image = result?.image?.toEntity();
      if (image == null) return null;
      await _local.save(image);
      return image;
    } catch (error) {
      AppLogger.warning(
        'NDVI sentinel retry falhou fieldId=$fieldId',
        tag: 'NDVI.Repository',
        error: error,
      );
      return null;
    }
  }

  Future<NdviImage> _maybeEnrichStatsFromPng(NdviImage image) async {
    if (ndviImageHasMeasuredStats(image) || !ndviIsColormapSource(image.source)) {
      return image;
    }
    final path = image.localPath;
    if (path == null || path.isEmpty) return image;
    final stats = computeNdviStatsFromColormapPngFile(File(path));
    if (stats == null) return image;

    final enriched = NdviImage(
      id: image.id,
      fieldId: image.fieldId,
      imageDate: image.imageDate,
      ndviMin: stats.ndviMin,
      ndviMax: stats.ndviMax,
      ndviMean: stats.ndviMean,
      imageUrl: image.imageUrl,
      localPath: image.localPath,
      source: image.source,
      fetchedAt: image.fetchedAt,
      syncStatus: image.syncStatus,
      cloudCoverage: image.cloudCoverage,
      sentinelDegradedReason: image.sentinelDegradedReason,
    );
    await _local.save(enriched);
    return enriched;
  }

  Future<List<NdviImage>> _enrichAllStats(List<NdviImage> images) async {
    final out = <NdviImage>[];
    for (final image in images) {
      out.add(await _maybeEnrichStatsFromPng(image));
    }
    return out;
  }

  NdviImage _firstRenderable(List<NdviImage> images) {
    for (final image in images) {
      if (ndviImageHasRenderableData(image)) return image;
    }
    return images.first;
  }

  Future<List<NdviImage>> _refreshIndex(
    String fieldId,
    FieldSummary? summary,
  ) async {
    if (summary == null || (summary.bbox == null && summary.geometry == null)) {
      AppLogger.warning(
        'NDVI indisponivel: talhao sem bbox/geometry fieldId=$fieldId',
        tag: 'NDVI.Repository',
      );
      return const [];
    }

    AppLogger.debug(
      'NDVI refresh index fieldId=$fieldId',
      tag: 'NDVI.Repository',
    );

    final result = await _remote.fetchNdvi(
      fieldId: fieldId,
      bbox: summary.bbox,
      geometry: summary.geometry,
    );
    if (result == null) return const [];

    if (result.image == null) {
      final reason = result.degradedReason?.trim();
      if (reason == null || reason.isEmpty) return const [];
      await _local.save(
        _unavailableImage(fieldId: fieldId, degradedReason: reason),
      );
      await _cachePolicy.markSynced(fieldId, _fingerprint(summary));
      final stored = await _local.getAll(fieldId);
      return stored.map((model) => model.toEntity()).toList();
    }

    final source = result.image?.source ?? 'auto';
    if (result.image != null) {
      await _local.save(result.image!.toEntity());
    }

    for (final date in result.availableDates) {
      if (result.image?.imageDate == date) continue;

      final existing = await _local.getByFieldIdAndDate(fieldId, date);
      if (existing != null && ndviModelHasRenderableData(existing)) continue;

      await _local.save(
        _dateStub(fieldId: fieldId, imageDate: date, source: source),
      );
    }

    await _cachePolicy.markSynced(fieldId, _fingerprint(summary));
    final all = await _local.getAll(fieldId);
    return _enrichAllStats(
      await _replacePlanetPreview(
        fieldId,
        summary,
        all.map((model) => model.toEntity()).toList(),
      ),
    );
  }

  NdviImage _unavailableImage({
    required String fieldId,
    required String degradedReason,
    String? dateKey,
  }) {
    final key = dateKey ?? ndviImageDateKey(DateTime.now());
    return NdviImage(
      id: '${fieldId}_$key',
      fieldId: fieldId,
      imageDate: ndviParseCivilImageDate(key),
      ndviMin: 0,
      ndviMax: 0,
      ndviMean: 0,
      source: 'unavailable',
      fetchedAt: DateTime.now(),
      syncStatus: 0,
      sentinelDegradedReason: degradedReason,
    );
  }

  NdviImage _dateStub({
    required String fieldId,
    required String imageDate,
    required String source,
  }) {
    return NdviImage(
      id: '${fieldId}_$imageDate',
      fieldId: fieldId,
      imageDate: ndviParseCivilImageDate(imageDate),
      ndviMin: 0,
      ndviMax: 0,
      ndviMean: 0,
      source: source,
      fetchedAt: DateTime.now(),
      syncStatus: 0,
    );
  }

  @override
  Future<void> save(NdviImage image) => _local.save(image);

  @override
  Future<void> retargetFieldCache(String fromFieldId, String toFieldId) async {
    await _local.retargetFieldId(fromFieldId, toFieldId);
    await _cachePolicy.retargetField(fromFieldId, toFieldId);
  }

  @override
  Future<void> deleteByFieldId(String fieldId) async {
    await _local.deleteAll(fieldId);
    await _remote.deletePngsForField(fieldId);
    await _cachePolicy.clear(fieldId);
    _sentinelRetried.removeWhere((k) => k.startsWith('$fieldId|'));
  }
}

/// Fallback quando nenhuma política é injetada (ex.: testes legados).
class _NoOpNdviCachePolicy implements NdviCachePolicy {
  @override
  Future<void> clear(String fieldId) async {}

  @override
  Future<void> retargetField(String fromFieldId, String toFieldId) async {}

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {}

  @override
  Future<bool> shouldInvalidate(
    String fieldId,
    String originFingerprint,
  ) async {
    return false;
  }
}
