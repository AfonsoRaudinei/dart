import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/media/occurrence_photo_remote.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/occurrence_photo_upload.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_report.dart';

class _Store implements OccurrencePhotoObjectStore {
  _Store({this.fail = false});

  bool fail;
  final uploads = <String>[];
  final downloads = <String>[];

  @override
  Future<void> upload(String path, Uint8List bytes, String type) async {
    if (fail) throw const SocketException('sem rede');
    uploads.add('$path $type');
  }

  @override
  Future<Uint8List> download(String path) async {
    downloads.add(path);
    if (fail) throw const SocketException('sem rede');
    return Uint8List.fromList([1, 2, 3]);
  }
}

class _Ledger implements OccurrencePhotoUploadLedger {
  Set<String> keys = {};

  @override
  Set<String> load() => {...keys};

  @override
  Future<void> save(Set<String> value) async => keys = {...value};
}

void main() {
  late Directory pasta;

  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('plugins.flutter.io/path_provider');
  final mensageiro =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    pasta = Directory.systemTemp.createTempSync('fotos');
    mensageiro.setMockMethodCallHandler(canal, (_) async => pasta.path);
  });
  tearDown(() {
    mensageiro.setMockMethodCallHandler(canal, null);
    pasta.deleteSync(recursive: true);
  });

  /// Caminho absoluto existente: o resolvedor o aceita sem plugin.
  String foto(String nome) {
    final file = File('${pasta.path}/$nome')..writeAsBytesSync([9]);
    return file.path;
  }

  test('lê galeria em texto ou JSON, sem as legendas e sem repetir', () {
    expect(
      occurrenceStoredPhotoPaths(
        'media/a.jpg',
        '{"insetos":["media/b.jpg","media/a.jpg"],'
            '"_captions":{"media/b.jpg":"folha"}}',
      ),
      ['media/b.jpg', 'media/a.jpg'],
    );
    expect(
      occurrenceStoredPhotoPaths(null, {
        'agua': ['media/c.jpg'],
      }),
      ['media/c.jpg'],
    );
    expect(occurrenceStoredPhotoPaths('', 'quebrado'), isEmpty);
  });

  test('chave usa só o nome do arquivo e recusa endereço e ".."', () {
    expect(
      OccurrencePhotoRemote.objectPath(
        'dono',
        'occ',
        '/var/mobile/x/Documents/media/img_1.jpg',
      ),
      'dono/occ/img_1.jpg',
    );
    for (final ruim in ['https://x.com/a.jpg', 'media/..', '', 'a..b.jpg']) {
      expect(OccurrencePhotoRemote.objectPath('dono', 'occ', ruim), isNull);
    }
    expect(OccurrencePhotoRemote.objectPath('', 'occ', 'a.jpg'), isNull);
  });

  Map<String, Object?> linha(String caminho, {String? outraConta}) => {
    'id': 'occ',
    'photo_path': caminho,
    'cached_by_user_id': outraConta,
  };

  test('envia a foto antiga uma vez e não repete', () async {
    final store = _Store();
    final ledger = _Ledger();
    final rows = [linha(foto('img_1.jpg'))];
    Future<int> enviar() => uploadPendingOccurrencePhotos(
      rows: rows,
      userId: 'dono',
      remote: OccurrencePhotoRemote(store),
      ledger: ledger,
    );

    expect(await enviar(), 1);
    expect(await enviar(), 0);
    expect(store.uploads, ['dono/occ/img_1.jpg image/jpeg']);
  });

  test('falha fica pendente e sobe na rodada seguinte', () async {
    final store = _Store(fail: true);
    final ledger = _Ledger();
    final rows = [linha(foto('img_2.jpg'))];
    Future<int> enviar() => uploadPendingOccurrencePhotos(
      rows: rows,
      userId: 'dono',
      remote: OccurrencePhotoRemote(store),
      ledger: ledger,
    );

    expect(await enviar(), 0);
    expect(ledger.keys, isEmpty);
    store.fail = false;
    expect(await enviar(), 1);
  });

  test('não envia ocorrência de outra conta nem arquivo ausente', () async {
    final store = _Store();
    final sent = await uploadPendingOccurrencePhotos(
      rows: [
        linha(foto('img_3.jpg'), outraConta: 'eu'),
        linha('${pasta.path}/sumiu.jpg'),
      ],
      userId: 'dono',
      remote: OccurrencePhotoRemote(store),
      ledger: _Ledger(),
    );

    expect(sent, 0);
    expect(store.uploads, isEmpty);
  });

  test(
    'baixa para media, não sobrescreve e não deixa arquivo parcial',
    () async {
      final store = _Store();
      Future<int> baixar() => OccurrencePhotoRemote(store).downloadMissing(
        ownerUserId: 'dono',
        occurrenceId: 'occ',
        storedPaths: ['media/img_4.jpg'],
        documentsDirectory: pasta,
      );

      expect(await baixar(), 1);
      expect(File('${pasta.path}/media/img_4.jpg').readAsBytesSync(), [
        1,
        2,
        3,
      ]);
      expect(await baixar(), 0);
      expect(store.downloads, hasLength(1));
      expect(Directory('${pasta.path}/media').listSync(), hasLength(1));
    },
  );

  test('sem acesso para depois de três falhas seguidas', () async {
    final store = _Store(fail: true);
    final arrived = await OccurrencePhotoRemote(store).downloadMissing(
      ownerUserId: 'dono',
      occurrenceId: 'occ',
      storedPaths: [for (var i = 0; i < 8; i++) 'media/$i.jpg'],
      documentsDirectory: pasta,
    );

    expect(arrived, 0);
    expect(store.downloads, hasLength(3));
  });

  test('relatório do vínculo baixa a capa e embute a foto', () async {
    final occurrences = ProducerLinkRepository.occurrenceRowsFromRemote([
      {
        'id': 'occ',
        'user_id': 'dono',
        'created_at': '2026-11-30T10:00:00Z',
        'photo_path': 'media/capa.jpg',
      },
    ]);
    final pedidos = <String>[];
    var chegou = false;

    final rows = await linkedOccurrenceReportRowsWithPhotos(
      occurrences,
      download:
          ({
            required ownerUserId,
            required occurrenceId,
            required storedPaths,
          }) async {
            pedidos.add('$ownerUserId/$occurrenceId/${storedPaths.single}');
            chegou = true;
            return 1;
          },
      encode: (path) async => chegou ? 'data:image/jpeg;base64,AQID' : null,
    );

    expect(pedidos, ['dono/occ/media/capa.jpg']);
    expect(rows.single['foto_base64'], startsWith('data:image/jpeg'));
  });
}
