import 'dart:convert';
import 'dart:io';

import 'package:soloforte_app/core/utils/app_logger.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/data/models/ndvi_image_model.dart';
import 'package:soloforte_app/modules/ndvi/data/processing/ndvi_colormap_stats_processor.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_image_utils.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_cache_row.dart';

/// Resultado bruto da Edge Function `ndvi-fetch`.
class NdviRemoteFetchResult {
  const NdviRemoteFetchResult({
    this.image,
    this.availableDates = const [],
    this.degradedReason,
  });

  final NdviImageModel? image;
  final List<String> availableDates;

  /// Motivo da edge quando não há PNG (HTTP 404). Não é exceção.
  final String? degradedReason;
}

class NdviRemoteDatasource {
  final SupabaseClient _client;
  final NdviImageFileStore _fileStore;
  final Future<FunctionResponse> Function(Map<String, dynamic> body)? _invoke;

  NdviRemoteDatasource(
    this._client, {
    NdviImageFileStore fileStore = const NdviImageFileStore(),
    Future<FunctionResponse> Function(Map<String, dynamic> body)? invoke,
  }) : _fileStore = fileStore,
       _invoke = invoke;

  Future<NdviRemoteFetchResult?> fetchNdvi({
    required String fieldId,
    List<double>? bbox,
    String? geometry,
    String? date,
    String source = 'auto',
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final body = <String, dynamic>{
      'area_id': fieldId,
      'source': source,
      'spectral_index': spectralIndex.wire,
    };
    if (bbox != null) body['bbox'] = bbox;
    final geometryJson = _decodeGeometry(geometry);
    if (geometryJson != null) body['geometry'] = geometryJson;
    if (date != null) body['date'] = date;

    final FunctionResponse response;
    try {
      response = _invoke != null
          ? await _invoke(body)
          : await _client.functions.invoke('ndvi-fetch', body: body);
    } on FunctionException catch (error) {
      if (error.status != 404) rethrow;
      final reason = _degradedReasonFromBody(error.details);
      AppLogger.debug(
        'ndvi-fetch 404 area_id=$fieldId date=${date ?? 'latest'}'
        '${reason == null ? '' : ' reason=$reason'}',
        tag: 'NDVI.Remote',
      );
      return NdviRemoteFetchResult(degradedReason: reason);
    }

    if (response.status == 404) {
      final reason = _degradedReasonFromBody(response.data);
      AppLogger.debug(
        'ndvi-fetch sem imagens para area_id=$fieldId date=${date ?? 'latest'}'
        '${reason == null ? '' : ' reason=$reason'}',
        tag: 'NDVI.Remote',
      );
      return NdviRemoteFetchResult(degradedReason: reason);
    }

    if (response.status != 200) {
      AppLogger.warning(
        'ndvi-fetch HTTP ${response.status} para area_id=$fieldId',
        tag: 'NDVI.Remote',
        error: response.data,
      );
      throw Exception(
        'ndvi-fetch retornou HTTP ${response.status}: ${response.data}',
      );
    }

    final data = response.data as Map<String, dynamic>;
    final availableDates =
        (data['available_dates'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        const <String>[];
    final image = await modelFromFunctionData(
      data: data,
      fieldId: fieldId,
      spectralIndex: spectralIndex,
    );

    return NdviRemoteFetchResult(
      image: image,
      availableDates: availableDates,
    );
  }

  Future<void> prunePngsForField(
    String fieldId, {
    required Set<String> keepPaths,
  }) => _fileStore.prunePngsForField(fieldId, keepPaths: keepPaths);

  String? _degradedReasonFromBody(Object? data) {
    if (data is! Map) return null;
    final errorCode = data['error'];
    if (errorCode == 'requested_date_unavailable') {
      return 'requested_date_unavailable';
    }
    final raw = data['sentinel_degraded_reason'];
    if (raw is! String) return null;
    final reason = raw.trim();
    return reason.isEmpty ? null : reason;
  }

  Future<NdviImageModel> modelFromFunctionData({
    required Map<String, dynamic> data,
    required String fieldId,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final imageDate = ndviNormalizeImageDateStorage(
      data['date'] as String? ?? data['image_date'] as String? ?? '',
    );
    final rawSource = data['source'] as String? ?? 'auto';
    final source = normalizeNdviSource(rawSource);
    final dateKey = ndviImageDateKey(ndviParseCivilImageDate(imageDate));
    final id = data['id'] as String? ??
        ndviCacheRowId(fieldId, dateKey, spectralIndex);
    final imageBase64 = data['image_base64'] as String?;
    final localPath = imageBase64 == null || imageBase64.isEmpty
        ? null
        : await _fileStore.saveBase64Png(
            imageBase64: imageBase64,
            fieldId: fieldId,
            imageDate: imageDate,
          );

    var ndviMin = (data['ndvi_min'] as num?)?.toDouble() ?? 0.0;
    var ndviMax = (data['ndvi_max'] as num?)?.toDouble() ?? 0.0;
    var ndviMean = (data['ndvi_mean'] as num?)?.toDouble() ?? 0.0;

    if (localPath != null &&
        ndviIsColormapSource(source) &&
        ndviMin == 0 &&
        ndviMax == 0 &&
        ndviMean == 0) {
      final stats = computeSpectralStatsFromColormapPngFile(
        File(localPath),
        spectralIndex: spectralIndex,
        refined: ndviIsRefinedSource(source),
      );
      if (stats != null) {
        ndviMin = stats.ndviMin;
        ndviMax = stats.ndviMax;
        ndviMean = stats.ndviMean;
      }
    }

    final cloudRaw = data['cloud_coverage'];
    final cloudCoverage = cloudRaw is num ? cloudRaw.toDouble() : null;
    final degradedRaw = data['sentinel_degraded_reason'] as String?;
    final degraded = degradedRaw?.trim();

    return NdviImageModel(
      id: id,
      fieldId: fieldId,
      imageDate: imageDate,
      ndviMin: ndviMin,
      ndviMax: ndviMax,
      ndviMean: ndviMean,
      imageUrl: data['image_url'] as String?,
      localPath: localPath,
      source: source,
      fetchedAt: DateTime.now().toIso8601String(),
      syncStatus: 0,
      cloudCoverage: cloudCoverage,
      sentinelDegradedReason:
          degraded == null || degraded.isEmpty ? null : degraded,
      spectralIndex: spectralIndex,
    );
  }
}

/// PNG recém-gravado pode ainda não ter linha no cache; a limpeza espera.
const Duration kNdviPngPruneGrace = Duration(minutes: 5);

class NdviImageFileStore {
  final Future<Directory> Function()? _directoryProvider;

  const NdviImageFileStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider;

  /// Cada download tem nome próprio. O Flutter guarda a imagem decodificada pelo
  /// caminho do arquivo: regravar o mesmo nome mantinha a antiga na tela.
  Future<String> saveBase64Png({
    required String imageBase64,
    required String fieldId,
    required String imageDate,
  }) async {
    final docs = _directoryProvider == null
        ? await getApplicationDocumentsDirectory()
        : await _directoryProvider();
    final dir = Directory(p.join(docs.path, 'ndvi'));
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final fileName = [
      'ndvi_color',
      _safePathSegment(fieldId),
      _safePathSegment(imageDate),
      DateTime.now().microsecondsSinceEpoch.toString(),
    ].join('_');
    final file = File(p.join(dir.path, '$fileName.png'));
    await file.writeAsBytes(base64Decode(imageBase64), flush: true);
    return file.path;
  }

  String _safePathSegment(String value) {
    final sanitized = value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '-');
    return sanitized.isEmpty ? 'unknown' : sanitized;
  }

  /// Apaga PNGs e máscaras do talhão que o cache não usa mais.
  Future<void> prunePngsForField(
    String fieldId, {
    required Set<String> keepPaths,
  }) async {
    final docs = _directoryProvider == null
        ? await getApplicationDocumentsDirectory()
        : await _directoryProvider();
    final dir = Directory(p.join(docs.path, 'ndvi'));
    if (!dir.existsSync()) return;

    final segment = _safePathSegment(fieldId);
    final colorPrefix = 'ndvi_color_${segment}_';
    final maskPrefix = 'ndvi_green_mask_${segment}_';
    final keepNames = keepPaths.map(p.basename).toSet();
    final limit = DateTime.now().subtract(kNdviPngPruneGrace);

    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!name.endsWith('.png')) continue;

      final String colorName;
      if (name.startsWith(colorPrefix)) {
        colorName = name;
      } else if (name.startsWith(maskPrefix)) {
        final rest = name
            .substring(maskPrefix.length)
            .replaceFirst(RegExp(r'_refined\.png$'), '.png');
        colorName = '$colorPrefix$rest';
      } else {
        continue;
      }
      if (keepNames.contains(colorName)) continue;

      try {
        if (entity.lastModifiedSync().isAfter(limit)) continue;
        await entity.delete();
      } catch (_) {}
    }
  }
}

Map<String, dynamic>? _decodeGeometry(String? geometry) {
  if (geometry == null || geometry.isEmpty) return null;
  try {
    final decoded = jsonDecode(geometry);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}
