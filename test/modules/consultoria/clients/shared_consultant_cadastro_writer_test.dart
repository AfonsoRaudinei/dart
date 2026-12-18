import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/consultoria/clients/infra/shared_consultant_cadastro_writer_adapter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory tempDir;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const userId = 'consultor-recebe';

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('shared_cadastro_writer');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => tempDir.path);
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
    await DatabaseHelper.instance.database;
  });

  setUp(() async {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember(userId);
    final db = await DatabaseHelper.instance.database;
    await db.delete('shared_consultant_cadastro_ids');
    await db.delete('shared_consultant_cadastros');
    await db.delete('client_culturas');
    await db.delete('fields');
    await db.delete('farms');
    await db.delete('drawings');
    await db.delete('occurrences');
    await db.delete('relatorios');
    await db.delete('relatorios_v2');
    await db.delete('clients');
  });

  tearDown(LocalSessionIdentity.resetForTesting);

  SharedConsultantCadastroPayload payload({Map<String, dynamic>? client}) {
    return SharedConsultantCadastroPayload(
      sourceClientId: 'origem-1',
      sourceConsultorUserId: 'dono',
      receiverUserId: userId,
      sharedByName: 'Consultor Dono',
      shareFarms: true,
      shareFields: true,
      shareOccurrences: true,
      shareReports: true,
      client:
          client ??
          {
            'id': 'origem-1',
            'nome': 'Fazenda Boa',
            'telefone': '63999999999',
            'email': 'a@b.c',
            'cidade': 'Pium',
            'uf': 'TO',
            'cpf_cnpj': '123',
            'observacoes': 'Solo bom',
            'foto_path': 'foto.png',
            'perfil_dominante': 'analitico',
            'perfil_pontos_a': 9,
          },
      farms: [
        {
          'id': 'farm-1',
          'nome': 'Sede',
          'municipio': 'Pium',
          'uf': 'TO',
          'area_total': 10,
        },
      ],
      fields: [
        {
          'id': 'field-1',
          'fazenda_id': 'farm-1',
          'nome': 'Talhão 1',
          'area_produtiva': 8,
        },
      ],
      culturas: [
        {'id': 'cult-1', 'cultura': 'soja', 'area_ha': 8},
      ],
      drawings: [
        {
          'id': 'draw-1',
          'created_at': '2026-01-01T00:00:00.000Z',
          'updated_at': '2026-01-01T00:00:00.000Z',
          'geometry': {
            'type': 'Polygon',
            'coordinates': [
              [
                [0, 0],
                [0, 1],
                [1, 1],
                [0, 0],
              ],
            ],
          },
          'properties': {
            'nome': 'Talhão 1',
            'tipo': 'talhao',
            'origem': 'desenhado',
            'status': 'finalizado',
            'autor_id': 'dono',
            'autor_tipo': 'consultor',
            'cliente_id': 'origem-1',
            'fazenda_id': 'farm-1',
            'area_ha': 8,
            'versao': 1,
            'ativo': true,
          },
        },
      ],
      occurrences: [
        {
          'id': 'occ-1',
          'client_id': 'origem-1',
          'field_id': 'field-1',
          'type': 'Alta',
          'description': 'Lagarta',
          'created_at': '2026-01-02T00:00:00.000Z',
          'updated_at': '2026-01-02T00:00:00.000Z',
          'category': 'insetos',
          'user_id': 'dono',
        },
      ],
      reports: [
        {
          'id': 'rel-1',
          'client_id': 'origem-1',
          'titulo': 'Visita',
          'descricao': 'Ok',
          'created_by': 'dono',
          'created_at': '2026-01-03T00:00:00.000Z',
          'updated_at': '2026-01-03T00:00:00.000Z',
        },
      ],
    );
  }

  test('copia o cadastro sem perfil e não duplica a origem', () async {
    final writer = SharedConsultantCadastroWriterAdapter();
    final first = await writer.materialize(payload());
    final second = await writer.materialize(payload());

    expect(first, isNotNull);
    expect(second, first);
    expect(first, isNot('origem-1'));

    final db = await DatabaseHelper.instance.database;
    final clients = await db.query(
      'clients',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(clients, hasLength(1));
    expect(clients.first['nome'], 'Fazenda Boa');
    expect(clients.first['observacoes'], 'Solo bom');
    expect(clients.first['perfil_dominante'], isNull);
    expect(clients.first['perfil_pontos_a'], isNull);
    expect(clients.first['sync_status'], 1);

    final farms = await db.query(
      'farms',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(farms, hasLength(1));
    expect(farms.first['id'], isNot('farm-1'));
    expect(farms.first['cliente_id'], first);

    final drawings = await db.query(
      'drawings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(drawings, hasLength(1));
    expect(drawings.first['id'], isNot(startsWith('vinc_')));
    expect(drawings.first['cliente_id'], first);
    expect(drawings.first['sync_status'], 'pending_sync');

    final reports = await db.query(
      'relatorios',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    expect(reports, hasLength(1));
    expect(reports.first['client_id'], first);

    final notice = await writer.noticeForLocalClient(first!);
    expect(notice?.message, 'Dados compartilhados por Consultor Dono.');

    await writer.markLeft('origem-1');
    expect(await writer.noticeForLocalClient(first), isNull);
    final kept = await db.query('clients', where: 'id = ?', whereArgs: [first]);
    expect(kept, hasLength(1));
  });
}
