import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../../core/contracts/i_ndvi_latest_lookup.dart';
import '../../../core/contracts/ndvi_spectral_index.dart';
import '../../../core/contracts/ndvi_latest_summary.dart';
import '../data/processing/ndvi_green_mask_processor.dart';
import '../data/repositories/i_ndvi_repository.dart';
import '../domain/entities/ndvi_image.dart';
import '../domain/ndvi_image_utils.dart';

/// Lookup neutro da última imagem NDVI. ADR-045.
class NdviLatestLookupAdapter implements INdviLatestLookup {
  NdviLatestLookupAdapter(this._repository);

  final INdviRepository _repository;

  @override
  Future<NdviLatestSummary?> getLatest(
    String fieldId, {
    String? imageDate,
    DateTime? onOrBefore,
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final NdviImage? image;
    if (imageDate != null && imageDate.isNotEmpty) {
      image = await _repository.ensureImageForDate(
        fieldId,
        imageDate,
        spectralIndex: spectralIndex,
      );
    } else if (onOrBefore != null) {
      image = await _newestOnOrBefore(
        fieldId,
        onOrBefore,
        spectralIndex: spectralIndex,
      );
    } else {
      image = await _repository.getLatestByFieldId(
        fieldId,
        spectralIndex: spectralIndex,
      );
    }
    if (image == null || !ndviImageHasRenderableData(image)) return null;

    String? greenMaskLocalPath;
    final localPath = image.localPath;
    if (localPath != null &&
        localPath.isNotEmpty &&
        ndviSupportsGreenMask(image.source)) {
      greenMaskLocalPath = await _resolveGreenMaskPath(
        localPath,
        refined: ndviIsRefinedSource(image.source),
      );
    }

    return NdviLatestSummary(
      imageDate: image.imageDate,
      ndviMean: image.ndviMean,
      ndviMin: image.ndviMin,
      ndviMax: image.ndviMax,
      sourceLabel: ndviSourceLabel(image.source),
      source: normalizeNdviSource(image.source),
      isColormap: ndviIsColormapSource(image.source),
      localPath: image.localPath,
      imageUrl: image.imageUrl,
      greenMaskLocalPath: greenMaskLocalPath,
    );
  }

  /// Quantas datas sem PNG são baixadas antes de aceitar uma cena mais antiga.
  static const int _maxDownloads = 3;

  Future<NdviImage?> _newestOnOrBefore(
    String fieldId,
    DateTime limit, {
    NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
  }) async {
    final limitKey = ndviImageDateKey(limit.toLocal());
    final candidates = [
      for (final image in await _repository.getByFieldId(
        fieldId,
        spectralIndex: spectralIndex,
      ))
        if (ndviImageDateKey(image.imageDate).compareTo(limitKey) <= 0 &&
            ndviIsColormapSource(image.source))
          image,
    ]..sort((a, b) => b.imageDate.compareTo(a.imageDate));

    var downloads = 0;
    for (final image in candidates) {
      if (ndviImageHasRenderableData(image)) {
        if (ndviImageIsBlank(image)) continue;
        return image;
      }
      if (downloads >= _maxDownloads) continue;
      downloads++;
      try {
        final ensured = await _repository.ensureImageForDate(
          fieldId,
          ndviImageDateKey(image.imageDate),
          spectralIndex: spectralIndex,
        );
        if (ensured != null &&
            ndviImageHasRenderableData(ensured) &&
            ndviIsColormapSource(ensured.source) &&
            ndviImageDateKey(ensured.imageDate).compareTo(limitKey) <= 0) {
          return ensured;
        }
      } catch (_) {
        // Sem rede: segue para a cena mais antiga que já está no aparelho.
      }
    }
    return null;
  }

  Future<String?> _resolveGreenMaskPath(
    String colorPath, {
    bool refined = false,
  }) async {
    try {
      final colorFile = File(colorPath);
      if (!await colorFile.exists()) return null;

      final maskPath = _greenMaskPathFor(colorPath, refined: refined);
      final maskFile = File(maskPath);
      final colorStat = await colorFile.stat();
      if (await maskFile.exists()) {
        final maskStat = await maskFile.stat();
        if (!maskStat.modified.isBefore(colorStat.modified)) {
          return maskPath;
        }
      }

      final bytes = await colorFile.readAsBytes();
      final source = img.decodeImage(bytes);
      if (source == null) return null;

      final mask = applyNdviGreenMask(source, refined: refined);
      final maskBytes = Uint8List.fromList(img.encodePng(mask));
      await maskFile.writeAsBytes(maskBytes, flush: true);
      return maskPath;
    } catch (_) {
      return null;
    }
  }

  String _greenMaskPathFor(String colorPath, {bool refined = false}) {
    final dir = p.dirname(colorPath);
    final extension = p.extension(colorPath);
    final basename = p.basenameWithoutExtension(colorPath);
    final maskBase = basename.startsWith('ndvi_color_')
        ? basename.replaceFirst('ndvi_color_', 'ndvi_green_mask_')
        : '${basename}_green_mask';
    final refinedTag = refined ? '_refined' : '';
    return p.join(dir, '$maskBase$refinedTag${extension.isEmpty ? '.png' : extension}');
  }
}
