import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_colormap.dart';

/// Estatísticas estimadas a partir do PNG colormap (evalscript Sentinel).
class NdviColormapStats {
  const NdviColormapStats({
    required this.indexMin,
    required this.indexMax,
    required this.indexMean,
    required this.lowClassPercent,
  });

  final double indexMin;
  final double indexMax;
  final double indexMean;

  /// Soma das duas classes mais baixas (vigor ou estresse hídrico).
  final double lowClassPercent;

  double get ndviMin => indexMin;
  double get ndviMax => indexMax;
  double get ndviMean => indexMean;
}

typedef _Bucket = ({int r, int g, int b, double value, String classKey});

List<_Bucket> _bucketsFor(
  NdviSpectralIndex index, {
  required bool refined,
}) {
  final classes = ndviSpectralColormapClasses(index, refined: refined);
  return [
    for (final item in classes)
      _rgbBucket(item.colorArgb(refined: refined), item.key, index),
  ];
}

_Bucket _rgbBucket(int argb, String classKey, NdviSpectralIndex index) {
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  final value = _representativeIndexValue(classKey, index);
  return (r: r, g: g, b: b, value: value, classKey: classKey);
}

double _representativeIndexValue(String classKey, NdviSpectralIndex index) {
  if (index == NdviSpectralIndex.ndmi) {
    return switch (classKey) {
      'muitoBaixo' => -0.2,
      'baixo' => -0.075,
      'intermediario' => 0.075,
      'bom' => 0.225,
      _ => 0.4,
    };
  }
  return switch (classKey) {
    'muitoBaixo' => -0.1,
    'baixo' => 0.1,
    'intermediario' => 0.3,
    'bom' => 0.5,
    _ => 0.75,
  };
}

double? estimateIndexFromColormapRgb(
  int red,
  int green,
  int blue, {
  required NdviSpectralIndex spectralIndex,
  bool refined = false,
}) {
  final buckets = _bucketsFor(spectralIndex, refined: refined);
  var best = double.infinity;
  double? value;
  String? classKey;
  for (final bucket in buckets) {
    final dr = red - bucket.r;
    final dg = green - bucket.g;
    final db = blue - bucket.b;
    final dist = (dr * dr + dg * dg + db * db).toDouble();
    if (dist < best) {
      best = dist;
      value = bucket.value;
      classKey = bucket.classKey;
    }
  }
  if (best > 120 * 120 || value == null || classKey == null) return null;
  return value;
}

double? estimateNdviFromColormapRgb(
  int red,
  int green,
  int blue, {
  bool refined = false,
}) =>
    estimateIndexFromColormapRgb(
      red,
      green,
      blue,
      spectralIndex: NdviSpectralIndex.ndvi,
      refined: refined,
    );

NdviColormapStats? computeSpectralStatsFromColormapPngFile(
  File file, {
  required NdviSpectralIndex spectralIndex,
  bool refined = false,
}) {
  if (!file.existsSync()) return null;
  img.Image? decoded;
  try {
    decoded = img.decodePng(file.readAsBytesSync());
  } catch (_) {
    return null;
  }
  if (decoded == null) return null;

  final buckets = _bucketsFor(spectralIndex, refined: refined);
  final values = <double>[];
  final classCounts = <String, int>{};
  final lowKeys = {
    for (final c in ndviSpectralColormapClasses(spectralIndex, refined: refined))
      if (c.countsAsLowVigorOrWaterStress) c.key,
  };

  for (var y = 0; y < decoded.height; y++) {
    for (var x = 0; x < decoded.width; x++) {
      final pixel = decoded.getPixel(x, y);
      if (pixel.a < 128) continue;
      var best = double.infinity;
      double? value;
      String? classKey;
      for (final bucket in buckets) {
        final dr = pixel.r.toInt() - bucket.r;
        final dg = pixel.g.toInt() - bucket.g;
        final db = pixel.b.toInt() - bucket.b;
        final dist = (dr * dr + dg * dg + db * db).toDouble();
        if (dist < best) {
          best = dist;
          value = bucket.value;
          classKey = bucket.classKey;
        }
      }
      if (best > 120 * 120 || value == null || classKey == null) continue;
      values.add(value);
      classCounts[classKey] = (classCounts[classKey] ?? 0) + 1;
    }
  }
  if (values.isEmpty) return null;

  final total = values.length;
  var lowCount = 0;
  for (final key in lowKeys) {
    lowCount += classCounts[key] ?? 0;
  }

  final sum = values.fold<double>(0, (a, b) => a + b);
  return NdviColormapStats(
    indexMin: values.reduce(math.min),
    indexMax: values.reduce(math.max),
    indexMean: sum / values.length,
    lowClassPercent: (lowCount / total) * 100,
  );
}

NdviColormapStats? computeNdviStatsFromColormapPngFile(File file) =>
    computeSpectralStatsFromColormapPngFile(
      file,
      spectralIndex: NdviSpectralIndex.ndvi,
    );