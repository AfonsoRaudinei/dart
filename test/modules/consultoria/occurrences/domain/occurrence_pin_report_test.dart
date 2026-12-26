import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence_pin_report.dart';

Occurrence _occ({
  required String id,
  String? groupId,
  required DateTime createdAt,
  String description = 'Ferrugem',
  String? category = 'doenca',
  String status = 'confirmed',
  String? deletedAt,
  String syncStatus = 'synced',
}) {
  return Occurrence(
    id: id,
    groupId: groupId,
    type: 'Média',
    description: description,
    category: category,
    status: status,
    createdAt: createdAt,
    deletedAt: deletedAt,
    syncStatus: syncStatus,
  );
}

void main() {
  test('sequência do pin vai da primeira ocorrência para a continuação', () {
    final first = _occ(
      id: 'raiz',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 1),
    );
    final second = _occ(
      id: 'cont',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 10),
      description: 'Avançou',
    );
    final sequence = occurrencePinReportSequence([second, first]);
    expect(sequence.map((o) => o.id), ['raiz', 'cont']);
  });

  test('rascunho vazio e ocorrência excluída ficam fora da sequência', () {
    final first = _occ(id: 'raiz', createdAt: DateTime.utc(2026, 12, 1));
    final stub = _occ(
      id: 'stub',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 11),
      description: '',
      category: null,
      status: 'draft',
    );
    final gone = _occ(
      id: 'gone',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 12),
      deletedAt: '2026-12-12T00:00:00Z',
    );
    expect(occurrencePinReportSequence([first, stub, gone]).map((o) => o.id), [
      'raiz',
    ]);
  });

  test('lista mostra um cartão por pin, com a ocorrência mais recente', () {
    final first = _occ(
      id: 'raiz',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 1),
    );
    final second = _occ(
      id: 'cont',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 10),
    );
    final other = _occ(id: 'outra', createdAt: DateTime.utc(2026, 12, 5));
    final cards = collapseOccurrencePinCards([
      first,
      second,
      other,
    ], oldestFirst: false);
    expect(cards.map((o) => o.id), ['cont', 'outra']);
    expect(occurrencePinReportCounts([first, second, other])['raiz'], 2);
    expect(occurrencePinReportCountLabel(2), '2 registros neste pin');
    expect(occurrencePinReportCountLabel(1), '');
  });

  test('cópia _cache_ não repete o registro no cartão nem na sequência', () {
    final owned = Occurrence(
      id: 'remote-nodulo',
      remoteId: 'remote-nodulo',
      groupId: 'remote-nodulo',
      type: 'Média',
      description: 'Baixa nodulação',
      category: 'nodulos',
      status: 'draft',
      createdAt: DateTime.utc(2026, 12, 7, 18, 13),
    );
    final cache = Occurrence(
      id: 'remote-nodulo_cache_producer-1',
      remoteId: 'remote-nodulo',
      cachedByUserId: 'producer-1',
      type: 'Média',
      description: 'Baixa nodulação',
      category: 'nodulos',
      status: 'draft',
      createdAt: DateTime.utc(2026, 12, 7, 18, 13),
    );
    final continuation = Occurrence(
      id: 'insetos-1',
      remoteId: 'insetos-1',
      groupId: 'remote-nodulo',
      type: 'Média',
      description: 'Insetos',
      category: 'insetos',
      status: 'draft',
      createdAt: DateTime.utc(2026, 12, 25, 20, 30),
    );

    expect(
      occurrencePinReportSequence([
        owned,
        cache,
        continuation,
      ]).map((o) => o.id),
      ['remote-nodulo', 'insetos-1'],
    );
    expect(
      collapseOccurrencePinCards([
        owned,
        cache,
        continuation,
      ], oldestFirst: false).map((o) => o.id),
      ['insetos-1'],
    );
    expect(
      occurrencePinReportCounts([owned, cache, continuation])['remote-nodulo'],
      2,
    );
  });

  test('combinado salvo pelo id da continuação ainda acha o pin', () {
    final first = _occ(
      id: 'raiz',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 1),
    );
    final second = _occ(
      id: 'cont',
      groupId: 'raiz',
      createdAt: DateTime.utc(2026, 12, 10),
    );
    expect(occurrencePinReportChapterKey(second), 'ocorrencia:raiz');
    expect(occurrencePinReportLegacyChapterKeys(second, [first, second]), [
      'ocorrencia:cont',
    ]);
  });
}
