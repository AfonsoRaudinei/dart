import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/ndvi/data/datasources/ndvi_local_datasource.dart';
import 'package:soloforte_app/modules/ndvi/domain/entities/ndvi_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  late Database db;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('ndvi_local_ds_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory' ||
              call.method == 'getApplicationDocumentsPath') {
            return tempDir.path;
          }
          return tempDir.path;
        });
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
    db = await DatabaseHelper.instance.database;
  });

  setUp(LocalSessionIdentity.resetForTesting);

  tearDown(() async {
    LocalSessionIdentity.resetForTesting();
    await db.delete('ndvi_cache');
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('ndvi_cache isolado por user_id', () async {
    final datasource = NdviLocalDatasource();
    final image = NdviImage(
      id: 'ndvi-1',
      fieldId: 'field-a',
      imageDate: DateTime.utc(2026, 7, 1),
      ndviMin: 0.1,
      ndviMax: 0.8,
      ndviMean: 0.5,
      source: 'auto',
      fetchedAt: DateTime.utc(2026, 7, 1, 12),
      syncStatus: 0,
    );

    LocalSessionIdentity.remember('user-a');
    await datasource.save(image);
    expect(await datasource.getLatest('field-a'), isNotNull);

    LocalSessionIdentity.remember('user-b');
    expect(await datasource.getLatest('field-a'), isNull);
    expect(await datasource.getAll('field-a'), isEmpty);

    LocalSessionIdentity.remember('user-a');
    expect(await datasource.getLatest('field-a'), isNotNull);
  });

  test('replaceAll troca só o talhão e o usuário atuais', () async {
    final datasource = NdviLocalDatasource();
    NdviImage image(String id, String fieldId, int day) => NdviImage(
      id: id,
      fieldId: fieldId,
      imageDate: DateTime(2026, 12, day),
      ndviMin: 0.1,
      ndviMax: 0.8,
      ndviMean: 0.5,
      source: 'sentinel',
      fetchedAt: DateTime(2026, 12, 18),
      syncStatus: 0,
    );

    LocalSessionIdentity.remember('user-b');
    // Dia próprio: a tabela só aceita uma linha por talhão e data.
    await datasource.save(image('b1', 'field-a', 3));
    LocalSessionIdentity.remember('user-a');
    await datasource.save(image('a1', 'field-a', 1));
    await datasource.save(image('c1', 'field-c', 1));

    await datasource.replaceAll('field-a', [
      image('a2', 'field-a', 10),
      image('a3', 'field-a', 12),
    ]);

    final rows = await datasource.getAll('field-a');
    expect(rows.map((row) => row.id), ['a3', 'a2']);
    expect(await datasource.getAll('field-c'), hasLength(1));
    LocalSessionIdentity.remember('user-b');
    expect((await datasource.getAll('field-a')).single.id, 'b1');
  });

  NdviImage imagemComArquivo(String caminho) => NdviImage(
    id: 'ndvi-arquivo',
    fieldId: 'field-arquivo',
    imageDate: DateTime.utc(2026, 11, 19),
    ndviMin: 0.1,
    ndviMax: 0.8,
    ndviMean: 0.5,
    localPath: caminho,
    source: 'sentinel',
    fetchedAt: DateTime.utc(2026, 11, 30),
    syncStatus: 0,
  );

  // A pasta do app muda numa atualização do iOS; o arquivo vai junto.
  const pastaAntiga =
      '/var/mobile/Containers/Data/Application/ANTIGA/Documents/ndvi';

  test('caminho da pasta antiga aponta para o arquivo na pasta atual', () async {
    final atual = File('${tempDir.path}/ndvi/ndvi_color_a.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);
    addTearDown(() => atual.deleteSync());
    final datasource = NdviLocalDatasource();
    LocalSessionIdentity.remember('user-a');
    await datasource.save(imagemComArquivo('$pastaAntiga/ndvi_color_a.png'));

    expect((await datasource.getAll('field-arquivo')).single.localPath,
        atual.path);
    expect((await datasource.getLatest('field-arquivo'))?.localPath,
        atual.path);
    expect(
      (await datasource.getByFieldIdAndDate(
        'field-arquivo',
        '2026-11-19',
      ))?.localPath,
      atual.path,
    );
  });

  test('arquivo que sumiu vira sem imagem, para ser buscado de novo', () async {
    final datasource = NdviLocalDatasource();
    LocalSessionIdentity.remember('user-a');
    await datasource.save(imagemComArquivo('$pastaAntiga/sumiu.png'));

    final lida = (await datasource.getAll('field-arquivo')).single;

    expect(lida.localPath, isNull);
    expect(lida.source, 'sentinel');
    expect(lida.ndviMean, 0.5);
  });

  test('caminho que existe fica como está', () async {
    final arquivo = File('${tempDir.path}/outra/imagem.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);
    addTearDown(() => arquivo.deleteSync());
    final datasource = NdviLocalDatasource();
    LocalSessionIdentity.remember('user-a');
    await datasource.save(imagemComArquivo(arquivo.path));

    expect((await datasource.getAll('field-arquivo')).single.localPath,
        arquivo.path);
  });
}
