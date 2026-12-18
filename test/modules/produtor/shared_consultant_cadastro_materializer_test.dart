import 'package:flutter_test/flutter_test.dart';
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

ProducerClientLink _link() {
  return ProducerClientLink(
    id: 'link-1',
    consultorUserId: 'dono',
    producerUserId: 'eu',
    clientId: 'origem-1',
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
}
