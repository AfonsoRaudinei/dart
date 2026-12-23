import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';
import 'package:soloforte_app/modules/ndvi/data/repositories/i_ndvi_repository.dart';
import 'dart:io';

import 'package:soloforte_app/modules/ndvi/data/processing/ndvi_colormap_stats_processor.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_storage.dart';

class NdviRepositoryImpl implements INdviRepository {
  final NdviLocalDatasource _local;
  final NdviRemoteDatasource _remote;
  final IFieldLookup _fieldLookup;
  final NdviCachePolicy _cachePolicy;
  final bool? Function() _isRefinedEnabled;
  final NdviSpectralIndex Function() _spectralIndex;
  final void Function(String fieldId, bool stale)? _onStaleChanged;

  /// Evita repetir `source: sentinel` para o mesmo Preview RGB nesta sessão.
  final Set<String> _sentinelRetried = {};

  /// Mapa e chips pedem o índice ao mesmo tempo; os dois esperam um só download.
  final Map<String, Future<({bool updated, String? reason})>> _inFlight = {};

  NdviRepositoryImpl(
    this._local,
    this._remote,
    this._fieldLookup, {
    NdviCachePolicy? cachePolicy,
    bool? Function()? isRefinedEnabled,
    NdviSpectralIndex Function()? spectralIndex,
    void Function(String fieldId, bool stale)? onStaleChanged,
  }) : _cachePolicy = cachePolicy ?? _NoOpNdviCachePolicy(),
       _isRefinedEnabled = isRefinedEnabled ?? (() => false),
       _spectralIndex = spectralIndex ?? (() => NdviSpectralIndex.ndvi),
       _onStaleChanged = onStaleChanged;

  String _fingerprint(
    FieldSummary summary,
    NdviSpectralIndex spectralIndex,
  ) =>
      ndviOriginFingerprintWithTier(
        summary,
        spectralIndex == NdviSpectralIndex.ndvi ? _isRefinedEnabled() : false,
        spectralIndex: spectralIndex,
      );

  /// Quantas das datas mais novas sem PNG o "último" tenta materializar antes
  /// de aceitar uma cena mais antiga.
  static const int _kLatestLazyAttempts = 3;

  @override
  Future<NdviImage?> getLatestByFieldId(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final images = await getByFieldId(fieldId, spectralIndex: spectralIndex);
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
          spectralIndex: spectralIndex,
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
  Future<List<NdviImage>> getByFieldId(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    return _normalizeIndex(
      await _loadIndex(fieldId, spectralIndex: spectralIndex),
      spectralIndex,
    );
  }

  /// Uma entrada por dia civil (linhas legadas em ISO duplicavam o dia) e
  /// ordem pela data, não pela string gravada.
  List<NdviImage> _normalizeIndex(
    List<NdviImage> images,
    NdviSpectralIndex spectralIndex,
  ) {
    images = [
      for (final image in images)
        if (ndviImageMatchesSpectralIndex(image.id, spectralIndex)) image,
    ];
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

  Future<List<NdviImage>> _loadIndex(
    String fieldId, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final summary = await _fieldLookup.findById(fieldId);
    final fingerprint = summary != null
        ? _fingerprint(summary, spectralIndex)
        : '';

    final cached = await _readCache(fieldId);
    final status = cached.isEmpty
        ? NdviCacheStatus.originChanged
        : await _cachePolicy.check(fieldId, fingerprint);
    if (cached.isNotEmpty && status == NdviCacheStatus.fresh) {
      AppLogger.debug(
        'NDVI cache hit fieldId=$fieldId count=${cached.length}',
        tag: 'NDVI.Repository',
      );
      return _readStoredIndex(fieldId, summary, spectralIndex: spectralIndex);
    }

    if (summary == null || (summary.bbox == null && summary.geometry == null)) {
      AppLogger.warning(
        'NDVI indisponivel: talhao sem bbox/geometry fieldId=$fieldId',
        tag: 'NDVI.Repository',
      );
      return const [];
    }

    // Com a mesma geometria, a imagem salva segue válida sem rede.
    final canServeCached =
        status != NdviCacheStatus.originChanged &&
        cached.any(
          (model) =>
              ndviModelHasRenderableData(model) &&
              ndviImageMatchesSpectralIndex(model.id, spectralIndex),
        );
    Future<List<NdviImage>> cachedIndex() => _enrichAllStats(
      _normalizeIndex(
        cached.map((model) => model.toEntity()).toList(),
        spectralIndex,
      ),
    );

    final ({bool updated, String? reason}) outcome;
    try {
      outcome = await _refreshIndex(
        fieldId,
        summary,
        keepHistory: status == NdviCacheStatus.expired,
        spectralIndex: spectralIndex,
      );
    } catch (error) {
      if (!canServeCached) rethrow;
      AppLogger.warning(
        'NDVI sem rede: mantendo imagens salvas fieldId=$fieldId',
        tag: 'NDVI.Repository',
        error: error,
      );
      _onStaleChanged?.call(fieldId, true);
      return cachedIndex();
    }

    if (outcome.updated) {
      return _readStoredIndex(fieldId, summary, spectralIndex: spectralIndex);
    }

    final reason = outcome.reason;
    final definitive = ndviIsDefinitiveFailure(reason);
    if (canServeCached) {
      if (definitive) {
        await _cachePolicy.markSynced(fieldId, fingerprint);
      }
      _onStaleChanged?.call(fieldId, !definitive);
      return cachedIndex();
    }

    if (reason == null) return const [];
      final failure = _unavailableImage(
      fieldId: fieldId,
      degradedReason: reason,
      spectralIndex: spectralIndex,
    );
    if (definitive) {
      await _replaceIndexRows(
        fieldId,
        _normalizeIndex([failure], spectralIndex),
        spectralIndex,
      );
      await _cachePolicy.markSynced(fieldId, fingerprint);
    }
    return [failure];
  }

  /// Versões antigas gravavam falha passageira; essas linhas são ignoradas.
  Future<List<NdviImageModel>> _readCache(String fieldId) async => [
    for (final model in await _local.getAll(fieldId))
      if (normalizeNdviSource(model.source) != 'unavailable' ||
          ndviIsDefinitiveFailure(model.sentinelDegradedReason))
        model,
  ];

  Future<List<NdviImage>> _readStoredIndex(
    String fieldId,
    FieldSummary? summary, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final stored = await _readCache(fieldId);
    final forIndex = [
      for (final model in stored)
        if (ndviImageMatchesSpectralIndex(model.id, spectralIndex))
          model.toEntity(),
    ];
    return _enrichAllStats(
      await _replacePlanetPreview(
        fieldId,
        summary,
        _normalizeIndex(forIndex, spectralIndex),
        spectralIndex: spectralIndex,
      ),
    );
  }

  Future<NdviImageModel?> _cachedModelForDate(
    String fieldId,
    String imageDate,
    NdviSpectralIndex spectralIndex,
  ) async {
    final dateKey = ndviImageDateKey(
      ndviParseCivilImageDate(
        imageDate.length >= 10 ? imageDate.substring(0, 10) : imageDate,
      ),
    );
    final expectedId = ndviImageStorageId(fieldId, dateKey, spectralIndex);
    for (final model in await _local.getAll(fieldId)) {
      if (ndviImageDateKey(ndviParseCivilImageDate(model.imageDate)) !=
          dateKey) {
        continue;
      }
      if (model.id != expectedId &&
          !ndviImageMatchesSpectralIndex(model.id, spectralIndex)) {
        continue;
      }
      return model;
    }
    return null;
  }

  @override
  Future<NdviImage?> ensureImageForDate(
    String fieldId,
    String imageDate, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final cached = await _cachedModelForDate(fieldId, imageDate, spectralIndex);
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
        spectralIndex: spectralIndex,
      );
      return replacement ?? cached.toEntity();
    }

    AppLogger.debug(
      'NDVI lazy fetch fieldId=$fieldId date=$imageDate index=${spectralIndex.wire}',
      tag: 'NDVI.Repository',
    );

    final result = await _remote.fetchNdvi(
      fieldId: fieldId,
      bbox: summary.bbox,
      geometry: summary.geometry,
      date: imageDate,
      spectralIndex: spectralIndex,
    );
    if (result?.image == null) {
      final reason = result?.degradedReason?.trim();
      if (reason == null || reason.isEmpty) return cached?.toEntity();
      final failure = _unavailableImage(
        fieldId: fieldId,
        degradedReason: reason,
        dateKey: imageDate,
        spectralIndex: spectralIndex,
      );
      // Falha passageira não é gravada: a próxima tentativa volta à rede.
      if (ndviIsDefinitiveFailure(reason)) await _local.save(failure);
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
    List<NdviImage> images, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    if (spectralIndex != NdviSpectralIndex.ndvi) return images;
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
      spectralIndex: spectralIndex,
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
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final attemptKey = '$fieldId|$dateKey|${spectralIndex.wire}';
    if (_sentinelRetried.contains(attemptKey)) return null;
    _sentinelRetried.add(attemptKey);

    try {
      final result = await _remote.fetchNdvi(
        fieldId: fieldId,
        bbox: summary.bbox,
        geometry: summary.geometry,
        date: dateKey,
        source: 'sentinel',
        spectralIndex: spectralIndex,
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

  /// Baixa o índice e só então troca o cache. Sem imagem nova, nada é apagado.
  /// [keepHistory] preserva as cenas já baixadas (mesma geometria e plano).
  Future<({bool updated, String? reason})> _refreshIndex(
    String fieldId,
    FieldSummary summary, {
    required bool keepHistory,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) {
    final key = '$fieldId|${_fingerprint(summary, spectralIndex)}';
    return _inFlight[key] ??= _fetchAndReplaceIndex(
      fieldId,
      summary,
      keepHistory: keepHistory,
      spectralIndex: spectralIndex,
    ).whenComplete(() {
      // Corpo em bloco: devolver o future removido faria ele esperar por si.
      _inFlight.remove(key);
    });
  }

  Future<({bool updated, String? reason})> _fetchAndReplaceIndex(
    String fieldId,
    FieldSummary summary, {
    required bool keepHistory,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    AppLogger.debug(
      'NDVI refresh index fieldId=$fieldId',
      tag: 'NDVI.Repository',
    );

    final result = await _remote.fetchNdvi(
      fieldId: fieldId,
      bbox: summary.bbox,
      geometry: summary.geometry,
      spectralIndex: spectralIndex,
    );
    final image = result?.image?.toEntity();
    if (result == null || image == null) {
      final reason = result?.degradedReason?.trim();
      return (
        updated: false,
        reason: reason == null || reason.isEmpty ? null : reason,
      );
    }

    final byDay = <String, NdviImage>{
      for (final date in result.availableDates)
        date: _dateStub(
          fieldId: fieldId,
          imageDate: date,
          source: image.source,
          spectralIndex: spectralIndex,
        ),
    };
    if (keepHistory) {
      final previous = await _local.getAll(fieldId);
      for (final item in _normalizeIndex(
        previous.map((model) => model.toEntity()).toList(),
        spectralIndex,
      )) {
        if (!ndviImageHasRenderableData(item) || ndviImageIsBlank(item)) {
          continue;
        }
        byDay[ndviImageDateKey(item.imageDate)] = item;
      }
    }
    final imageKey = ndviImageDateKey(image.imageDate);
    final saved = byDay[imageKey];
    final savedIsBetter =
        saved != null &&
        ndviImageHasRenderableData(saved) &&
        ndviIsColormapSource(saved.source) &&
        !ndviIsColormapSource(image.source);
    if (!savedIsBetter) byDay[imageKey] = image;

    await _replaceIndexRows(
      fieldId,
      byDay.values.toList(),
      spectralIndex,
    );
    await _cachePolicy.markSynced(fieldId, _fingerprint(summary, spectralIndex));
    _onStaleChanged?.call(fieldId, false);
    await _remote.prunePngsForField(
      fieldId,
      keepPaths: {
        for (final item in byDay.values)
          if (item.localPath?.isNotEmpty ?? false) item.localPath!,
      },
    );
    return (updated: true, reason: null);
  }

  Future<void> _replaceIndexRows(
    String fieldId,
    List<NdviImage> indexRows,
    NdviSpectralIndex spectralIndex,
  ) async {
    final previous = await _local.getAll(fieldId);
    final others = [
      for (final model in previous)
        if (!ndviImageMatchesSpectralIndex(model.id, spectralIndex))
          model.toEntity(),
    ];
    await _local.replaceAll(fieldId, [...others, ...indexRows]);
  }

  NdviImage _unavailableImage({
    required String fieldId,
    required String degradedReason,
    String? dateKey,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) {
    final key = dateKey ?? ndviImageDateKey(DateTime.now());
    return NdviImage(
      id: ndviImageStorageId(fieldId, key, spectralIndex),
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
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) {
    return NdviImage(
      id: ndviImageStorageId(fieldId, imageDate, spectralIndex),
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
  Future<void> refreshByFieldId(String fieldId) async {
    _sentinelRetried.removeWhere((k) => k.startsWith('$fieldId|'));

    final summary = await _fieldLookup.findById(fieldId);
    final cached = await _local.getAll(fieldId);
    if (summary == null ||
        (summary.bbox == null && summary.geometry == null) ||
        !cached.any(ndviModelHasRenderableData)) {
      // Nada a preservar: quem recarrega busca de novo e mostra o próprio erro.
      await _local.deleteAll(fieldId);
      await _cachePolicy.clear(fieldId);
      return;
    }

    try {
      final outcome = await _refreshIndex(
        fieldId,
        summary,
        keepHistory: false,
        spectralIndex: _spectralIndex(),
      );
      if (!outcome.updated) _onStaleChanged?.call(fieldId, true);
    } catch (error) {
      AppLogger.warning(
        'NDVI recarregar falhou: mantendo imagens salvas fieldId=$fieldId',
        tag: 'NDVI.Repository',
        error: error,
      );
      _onStaleChanged?.call(fieldId, true);
    }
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
  Future<NdviCacheStatus> check(
    String fieldId,
    String originFingerprint,
  ) async {
    return NdviCacheStatus.fresh;
  }
}
