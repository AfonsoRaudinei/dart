import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_spectral_colormap.dart';

void main() {
  final edgeFunction = File(
    'supabase/functions/ndvi-fetch/index.ts',
  ).readAsStringSync();

  test('resposta inclui payload completo de NDVI', () {
    expect(edgeFunction, contains('available_dates'));
    expect(edgeFunction, contains('ndvi_min'));
    expect(edgeFunction, contains('ndvi_max'));
    expect(edgeFunction, contains('ndvi_mean'));
    expect(edgeFunction, contains('is_ndvi'));
    expect(edgeFunction, contains('image_base64'));
  });

  test('legenda do app usa as cores que a funcao pinta', () {
    List<int> paintedColors(String constName) {
      final start = edgeFunction.indexOf('const $constName = `');
      expect(start, isNonNegative, reason: constName);
      final script = edgeFunction.substring(
        start,
        edgeFunction.indexOf('`;', start),
      );
      int evalRgbChannel(String raw) {
        final expr = raw.trim();
        final div = RegExp(r'^(\d+)\s*/\s*(\d+)$').firstMatch(expr);
        if (div != null) {
          return ((int.parse(div.group(1)!) / int.parse(div.group(2)!)) * 255)
              .round();
        }
        return (double.parse(expr) * 255).round();
      }

      final colors = RegExp(
        r'return \[([^,]+), ([^,]+), ([^,]+), sample\.dataMask\]',
      ).allMatches(script).map((match) {
        final rgb = [
          evalRgbChannel(match.group(1)!),
          evalRgbChannel(match.group(2)!),
          evalRgbChannel(match.group(3)!),
        ];
        return 0xFF000000 | rgb[0] << 16 | rgb[1] << 8 | rgb[2];
      }).toList();
      // A primeira e o cinza de divisao por zero, fora das classes.
      return colors.skip(1).toList();
    }

    List<int> legendColors({required bool refined}) => [
      for (final item in NdviColorClass.values.reversed)
        item.argb(refined: refined),
    ];

    expect(paintedColors('NDVI_EVALSCRIPT'), legendColors(refined: false));
    expect(
      paintedColors('NDVI_REFINED_EVALSCRIPT'),
      legendColors(refined: true),
    );

    List<int> spectralLegendColors(NdviSpectralIndex index) => [
      for (final item in ndviSpectralColormapClasses(index).reversed)
        item.colorArgb(refined: false),
    ];

    expect(paintedColors('NDRE_EVALSCRIPT'), spectralLegendColors(NdviSpectralIndex.ndre));
    expect(paintedColors('NDMI_EVALSCRIPT'), spectralLegendColors(NdviSpectralIndex.ndmi));
  });

  test('Planet fallback e marcado como preview RGB, nao NDVI', () {
    expect(edgeFunction, contains('planet_preview'));
    expect(edgeFunction, contains('is_ndvi: usedSource === "sentinel"'));
    expect(edgeFunction, contains('Fallback: Planet (preview RGB'));
  });

  test('Sentinel permanece fonte primaria com stats dedicados', () {
    expect(edgeFunction, contains('fetchSentinelNdviStats'));
    expect(edgeFunction, contains('PNG.sync.read(Buffer.from(bytes))'));
    expect(edgeFunction, contains('sampleType: "UINT8"'));
    expect(edgeFunction, contains('NDVI_STATS_SAMPLE_EVALSCRIPT'));
    expect(edgeFunction, contains('SENTINEL_HUB_TOKEN'));
    expect(edgeFunction, contains('resolveAccessTokenForBackend'));
    expect(edgeFunction, contains('CDSE_API_BASE'));
    expect(edgeFunction, contains('NDVI_SENTINEL_PROVIDER'));
    expect(edgeFunction, contains('sentinel_degraded_reason'));
  });

  test('catalogo Sentinel usa revisita de 5 dias e eo:cloud_cover', () {
    expect(edgeFunction, contains('SENTINEL_REVISIT_WINDOW_DAYS = 5'));
    expect(edgeFunction, contains('thinSentinelDatesByRevisit'));
    expect(edgeFunction, contains('eo:cloud_cover'));
  });

  test('catalogo pagina sem sortby, ordena local e usa dia civil BR', () {
    expect(edgeFunction, isNot(contains('sortby:')));
    expect(edgeFunction, contains('.sort(newestFirst)'));
    expect(edgeFunction, contains('civilDateKeyBr'));
    expect(edgeFunction, contains('civilDateKeyFromIso8601'));
    expect(edgeFunction, contains('requested_date_unavailable'));
    expect(edgeFunction, contains('requestedDateNotAvailable'));
  });

  test('catalogo 80 para todos e cores do Ouro ate 30', () {
    expect(edgeFunction, contains('CATALOG_CLOUD_MAX = 80'));
    expect(edgeFunction, contains('REFINED_SCENE_CLOUD_MAX = 30'));
  });

  test('NDRE NDMI evalscripts e spectral_index no handler', () {
    expect(edgeFunction, contains('const NDRE_EVALSCRIPT'));
    expect(edgeFunction, contains('const NDMI_EVALSCRIPT'));
    expect(edgeFunction, contains('107 / 255, 56 / 255, 26 / 255'));
    expect(edgeFunction, contains('ndre / 0.65'));
    expect(edgeFunction, contains('parseSpectralIndex'));
    expect(edgeFunction, contains('body.spectral_index'));
    expect(edgeFunction, contains('spectral_index: spectralIndex'));
    expect(edgeFunction, contains('(sample.B08 - sample.B05)'));
    expect(edgeFunction, contains('(sample.B08 - sample.B11)'));
    expect(
      edgeFunction,
      contains('if (isCloud(sample)) return [0, 0, 0, 0];'),
    );
    final ndreBlock = edgeFunction.substring(
      edgeFunction.indexOf('const NDRE_EVALSCRIPT'),
      edgeFunction.indexOf('const NDMI_EVALSCRIPT'),
    );
    final ndmiBlock = edgeFunction.substring(
      edgeFunction.indexOf('const NDMI_EVALSCRIPT'),
      edgeFunction.indexOf('function evalscriptForSpectralIndex'),
    );
    expect(ndreBlock, contains('"SCL"'));
    expect(ndmiBlock, contains('"SCL"'));
    expect(ndreBlock, contains('if (isCloud(sample))'));
    expect(ndmiBlock, contains('if (isCloud(sample))'));
  });

  test('validacao de entrada exige area_id e bbox ou geometry', () {
    expect(
      edgeFunction,
      contains('area_id e bbox ou geometry são obrigatórios'),
    );
    expect(edgeFunction, contains('bboxFromGeometry'));
  });

  test('Process API usa bbox como extensao e saida proporcional', () {
    expect(edgeFunction, contains('function sentinelProcessBounds'));
    expect(edgeFunction, contains('if (geometry) bounds.geometry = geometry'));
    expect(edgeFunction, contains('function outputSizeForBbox'));
    expect(edgeFunction, contains('sentinelProcessBounds(bbox, geometry)'));
    expect(edgeFunction, contains('outputSizeForBbox(bbox, 512)'));
    expect(edgeFunction, isNot(contains('width: 512')));
    expect(edgeFunction, isNot(contains('height: 512')));
  });

  test('404 explicito quando nenhuma imagem esta disponivel', () {
    expect(edgeFunction, contains('no_images_available'));
    expect(edgeFunction, contains('status: 404'));
  });

  test('Ouro refinado: evalscript e user_plans', () {
    expect(edgeFunction, contains('sentinel_refined'));
    expect(edgeFunction, contains('NDVI_REFINED_EVALSCRIPT'));
    expect(edgeFunction, contains('0.85, 0.92, 0.35'));
    expect(edgeFunction, contains('user_plans'));
    expect(edgeFunction, contains('userHasActiveOuroPlan'));
    expect(edgeFunction, isNot(contains('linkedConsultantHasActiveOuro')));
    expect(edgeFunction, contains('createClient'));
    expect(edgeFunction, contains('auth.getUser'));
    expect(
      edgeFunction,
      contains('is_ndvi: usedSource === "sentinel" || usedSource === "sentinel_refined"'),
    );
  });

  test('catalogo parametrizado por cloudMax', () {
    expect(edgeFunction, contains('cloudMax = 80'));
    expect(edgeFunction, contains('eo:cloud_cover <'));
    expect(edgeFunction, contains('cloudMax = 80'));
  });

  test('cloud_coverage e a nuvem dentro do talhao', () {
    expect(edgeFunction, contains('Math.round(sample.cloudPercent)'));
    expect(edgeFunction, contains('cloud_coverage: cloudCoverage'));
  });

  test('process com geometria que falha repete só com bbox', () {
    expect(edgeFunction, contains('processGeometry = undefined'));
    expect(
      edgeFunction,
      contains('Polígono recusado pelo process: repete só com bbox'),
    );
  });
}
