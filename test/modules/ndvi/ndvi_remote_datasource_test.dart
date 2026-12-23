import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_remote_datasource.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late Directory tempDir;
  late NdviRemoteDatasource datasource;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ndvi_remote_test_');
    datasource = NdviRemoteDatasource(
      SupabaseClient('https://example.supabase.co', 'anon-key'),
      fileStore: NdviImageFileStore(directoryProvider: () async => tempDir),
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('image_base64 retornado pela Edge Function vira localPath', () async {
    final pngBytes = <int>[137, 80, 78, 71, 13, 10, 26, 10];

    final model = await datasource.modelFromFunctionData(
      fieldId: 'talhao:01',
      data: {
        'date': '2026-06-01',
        'source': 'sentinel',
        'image_base64': base64Encode(pngBytes),
      },
    );

    expect(model.imageUrl, isNull);
    expect(model.localPath, isNotNull);

    final savedFile = File(model.localPath!);
    expect(await savedFile.exists(), isTrue);
    expect(await savedFile.readAsBytes(), pngBytes);
    expect(savedFile.path, contains('ndvi_color_talhao-01_2026-06-01_'));
  });

  test(
    'image_url continua como fallback quando image_base64 não vem',
    () async {
      final model = await datasource.modelFromFunctionData(
        fieldId: 'talhao-01',
        data: {
          'date': '2026-06-01',
          'source': 'planet',
          'image_url': 'https://cdn.example.com/ndvi.png',
        },
      );

      expect(model.localPath, isNull);
      expect(model.imageUrl, 'https://cdn.example.com/ndvi.png');
      expect(model.source, 'planet_preview');
    },
  );

  test('novo download da mesma data usa outro arquivo e limpa o antigo', () async {
    Future<String> download(List<int> bytes) async {
      final model = await datasource.modelFromFunctionData(
        fieldId: 'talhao-01',
        data: {
          'date': '2026-06-01',
          'source': 'sentinel',
          'image_base64': base64Encode(bytes),
        },
      );
      return model.localPath!;
    }

    final first = File(await download([1]));
    final mask = File(
      first.path.replaceFirst('ndvi_color_', 'ndvi_green_mask_'),
    )..writeAsBytesSync([9]);
    final other = File('${first.parent.path}/ndvi_color_talhao-02_x.png')
      ..writeAsBytesSync([7]);
    final second = File(await download([2]));
    expect(second.path, isNot(first.path));

    // Recém-gravado: pode ser de um download que ainda não virou linha.
    await datasource.prunePngsForField('talhao-01', keepPaths: {second.path});
    expect(first.existsSync(), isTrue);

    final old = DateTime.now().subtract(kNdviPngPruneGrace * 2);
    for (final file in [first, mask, other, second]) {
      file.setLastModifiedSync(old);
    }
    await datasource.prunePngsForField('talhao-01', keepPaths: {second.path});
    expect(first.existsSync(), isFalse);
    expect(mask.existsSync(), isFalse);
    expect(second.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);
  });

  test('imagem colorida original e preservada ao salvar localPath', () async {
    final colored = img.Image(width: 3, height: 1)
      ..setPixelRgb(0, 0, 255, 0, 0)
      ..setPixelRgb(1, 0, 255, 255, 0)
      ..setPixelRgb(2, 0, 0, 180, 0);

    final model = await datasource.modelFromFunctionData(
      fieldId: 'talhao-01',
      data: {
        'date': '2026-06-01',
        'source': 'sentinel',
        'image_base64': base64Encode(img.encodePng(colored)),
      },
    );

    final saved = img.decodePng(await File(model.localPath!).readAsBytes());
    expect(saved, isNotNull);
    expect(saved!.getPixel(0, 0).r.toInt(), 255);
    expect(saved.getPixel(0, 0).g.toInt(), 0);
    expect(saved.getPixel(1, 0).r.toInt(), 255);
    expect(saved.getPixel(1, 0).g.toInt(), 255);
    expect(saved.getPixel(2, 0).r.toInt(), 0);
    expect(saved.getPixel(2, 0).g.toInt(), 180);
  });

  test('modelFromFunctionData preserva estatísticas NDVI da Edge Function', () async {
    final model = await datasource.modelFromFunctionData(
      fieldId: 'talhao-01',
      data: {
        'date': '2026-06-01',
        'source': 'sentinel',
        'ndvi_min': 0.12,
        'ndvi_max': 0.88,
        'ndvi_mean': 0.55,
      },
    );

    expect(model.ndviMin, 0.12);
    expect(model.ndviMax, 0.88);
    expect(model.ndviMean, 0.55);
  });

  test('fetchNdvi envia spectral_index no body', () async {
    Map<String, dynamic>? captured;
    final local = NdviRemoteDatasource(
      SupabaseClient('https://example.supabase.co', 'anon-key'),
      invoke: (body) async {
        captured = body;
        throw const FunctionException(status: 404, details: {});
      },
    );

    await local.fetchNdvi(
      fieldId: 'talhao-01',
      bbox: const [-48.4, -10.4, -48.2, -10.2],
      spectralIndex: NdviSpectralIndex.ndre,
    );

    expect(captured?['spectral_index'], 'ndre');
  });

  test('FunctionException 404 vira motivo sem lançar', () async {
    final local = NdviRemoteDatasource(
      SupabaseClient('https://example.supabase.co', 'anon-key'),
      invoke: (_) async {
        throw const FunctionException(
          status: 404,
          details: {'sentinel_degraded_reason': 'cdse_process_failed'},
        );
      },
    );

    final result = await local.fetchNdvi(
      fieldId: 'talhao-01',
      bbox: const [-48.4, -10.4, -48.2, -10.2],
    );

    expect(result?.image, isNull);
    expect(result?.degradedReason, 'cdse_process_failed');
  });

  test('FunctionException diferente de 404 continua exceção', () async {
    final local = NdviRemoteDatasource(
      SupabaseClient('https://example.supabase.co', 'anon-key'),
      invoke: (_) async {
        throw const FunctionException(status: 500, details: 'boom');
      },
    );

    expect(
      () => local.fetchNdvi(
        fieldId: 'talhao-01',
        bbox: const [-48.4, -10.4, -48.2, -10.2],
      ),
      throwsA(isA<FunctionException>()),
    );
  });

  test('modelFromFunctionData normaliza planet legado para planet_preview', () async {
    final model = await datasource.modelFromFunctionData(
      fieldId: 'talhao-01',
      data: {
        'date': '2026-06-01',
        'source': 'planet',
        'image_url': 'https://cdn.example.com/preview.png',
      },
    );

    expect(model.source, 'planet_preview');
  });
}
