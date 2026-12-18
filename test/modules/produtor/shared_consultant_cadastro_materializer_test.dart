import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/shared_consultant_cadastro_materializer.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeWriter implements ISharedConsultantCadastroWriter {
  final payloads = <SharedConsultantCadastroPayload>[];
  final sources = <String>{};

  @override
  Future<String?> materialize(SharedConsultantCadastroPayload payload) async {
    payloads.add(payload);
    sources.add(payload.sourceClientId);
    return 'local-${payload.sourceClientId}';
  }

  @override
  Future<bool> alreadyMaterialized(String sourceClientId) async =>
      sources.contains(sourceClientId);

  @override
  Future<Set<String>> materializedSourceClientIds() async => sources;

  @override
  Future<String?> localClientIdForSource(String sourceClientId) async =>
      sources.contains(sourceClientId) ? 'local-$sourceClientId' : null;

  @override
  Future<SharedCadastroNotice?> noticeForLocalClient(
    String localClientId,
  ) async => null;

  @override
  Future<void> markLeft(String sourceClientId) async {}
}

ProducerClientLink _link({
  String id = 'link-1',
  String clientId = 'origem-1',
}) {
  return ProducerClientLink(
    id: id,
    consultorUserId: 'dono',
    producerUserId: 'eu',
    clientId: clientId,
    status: 'active',
    expiresAt: DateTime(2030),
    usedAt: DateTime(2026),
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    share: const ProducerShareSelection(),
  );
}

void main() {
  test('tira perfil do cadastro remoto', () {
    final clean = SharedConsultantCadastroMaterializer.stripPerfil({
      'nome': 'Ana',
      'observacoes': 'ok',
      'perfil_dominante': 'analitico',
      'perfil_pontos_a': 3,
    });
    expect(clean['nome'], 'Ana');
    expect(clean['observacoes'], 'ok');
    expect(clean.containsKey('perfil_dominante'), isFalse);
    expect(clean.containsKey('perfil_pontos_a'), isFalse);
  });

  test('produtor não materializa o cadastro', () async {
    final writer = _FakeWriter();
    final materializer = SharedConsultantCadastroMaterializer(
      client: SupabaseClient('https://example.test', 'anon'),
      writer: writer,
      isConsultor: () async => false,
    );

    await materializer.materializeLink(_link(), occurrencesAllowed: true);
    expect(writer.payloads, isEmpty);
  });

  test('origem já copiada ainda pede o writer para retomar filhos', () async {
    final writer = _FakeWriter()..sources.add('origem-1');
    final materializer = SharedConsultantCadastroMaterializer(
      client: SupabaseClient('https://example.test', 'anon'),
      writer: writer,
      isConsultor: () async => true,
    );

    await expectLater(
      materializer.materializeLink(_link(), occurrencesAllowed: true),
      throwsA(anything),
    );
    expect(writer.payloads, isEmpty);
  });

  test('aceite não engole falha da cópia', () async {
    final writer = _FakeWriter();
    final materializer = SharedConsultantCadastroMaterializer(
      client: SupabaseClient('https://example.test', 'anon'),
      writer: writer,
      isConsultor: () async => true,
    );

    await expectLater(
      materializer.materializeAfterAccept(
        _link(),
        occurrenceEligibleClientIds: {},
      ),
      throwsA(isA<SharedCadastroCopyAfterAcceptException>()),
    );
    expect(writer.payloads, isEmpty);
  });

  test(
    'vínculos ativos tentam os demais e relançam a primeira falha',
    () async {
      final requested = <String>[];
      final mockClient = MockClient((request) async {
        final body = request.body.isEmpty
            ? const <String, dynamic>{}
            : jsonDecode(request.body);
        final clientId = body is Map
            ? (body['p_client_id'] as String? ?? '')
            : '';
        if (clientId.isNotEmpty) requested.add(clientId);
        return http.Response(
          jsonEncode({
            'code': 'PGRST301',
            'message': 'falha-$clientId',
            'details': null,
            'hint': null,
          }),
          500,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      });
      final writer = _FakeWriter();
      final materializer = SharedConsultantCadastroMaterializer(
        client: SupabaseClient(
          'https://example.test',
          'anon',
          httpClient: mockClient,
        ),
        writer: writer,
        isConsultor: () async => true,
      );

      await expectLater(
        materializer.materializeActiveLinks(
          [
            _link(),
            _link(id: 'link-2', clientId: 'origem-2'),
          ],
          occurrenceEligibleClientIds: {},
        ),
        throwsA(
          isA<PostgrestException>().having(
            (error) => error.message,
            'message',
            contains('falha-origem-1'),
          ),
        ),
      );
      expect(requested, containsAll(['origem-1', 'origem-2']));
      expect(writer.payloads, isEmpty);
    },
  );
}
