import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/data/processing/ndvi_colormap_stats_processor.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_colormap.dart';

void main() {
  test('estimateNdviFromColormapRgb mapeia amarelo para faixa media', () {
    final ndvi = estimateNdviFromColormapRgb(255, 204, 0);
    expect(ndvi, closeTo(0.3, 0.01));
  });

  test('estimateNdviFromColormapRgb mapeia amarelo-esverdeado Ouro refinado', () {
    final ndvi = estimateNdviFromColormapRgb(
      217,
      235,
      89,
      refined: true,
    );
    expect(ndvi, closeTo(0.3, 0.01));
  });

  test('NDMI marrom conta como estresse hidrico, nao vigor NDVI', () {
    const r = 0x6B;
    const g = 0x38;
    const b = 0x1A;
    final dry = estimateIndexFromColormapRgb(
      r,
      g,
      b,
      spectralIndex: NdviSpectralIndex.ndmi,
    );
    expect(dry, isNotNull);

    final path = _writeSolidPng(r, g, b);
    addTearDown(() => path.deleteSync());
    final stats = computeSpectralStatsFromColormapPngFile(
      path,
      spectralIndex: NdviSpectralIndex.ndmi,
    );
    expect(stats, isNotNull);
    expect(stats!.lowClassPercent, closeTo(100, 0.1));
    expect(
      ndviSpectralLowClassPercentLabel(NdviSpectralIndex.ndmi),
      '% estresse hídrico',
    );
    expect(
      ndviSpectralLowClassPercentLabel(NdviSpectralIndex.ndvi),
      '% vigor baixo',
    );
  });
}

File _writeSolidPng(int r, int g, int b) {
  final image = img.Image(width: 4, height: 4);
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < 4; x++) {
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }
  final file = File(
    '${Directory.systemTemp.path}/ndmi_stats_${DateTime.now().microsecondsSinceEpoch}.png',
  );
  file.writeAsBytesSync(img.encodePng(image));
  return file;
}