import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence_same_point.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_same_point_sheet.dart';

Occurrence _occ(
  String id, {
  double lat = -10.0,
  double long = -48.0,
  String? groupId,
  int minute = 0,
  String category = 'doenca',
}) {
  return Occurrence(
    id: id,
    type: 'media',
    description: 'obs $id',
    lat: lat,
    long: long,
    createdAt: DateTime(2026, 12, 1, 10, minute),
    category: category,
    status: 'confirmed',
    groupId: groupId,
  );
}

void main() {
  group('occurrencesAtSamePoint', () {
    test(
      '3 ocorrências de grupos diferentes no mesmo ponto aparecem todas',
      () {
        final a = _occ('a', minute: 1);
        final b = _occ('b', minute: 2);
        final c = _occ('c', minute: 3);
        final result = occurrencesAtSamePoint(a, [a, b, c]);
        expect(result.map((o) => o.id), ['c', 'b', 'a']);
      },
    );

    test('continuações do mesmo grupo viram um item só (o mais recente)', () {
      final a = _occ('a', minute: 1);
      final a2 = _occ('a2', groupId: 'a', minute: 5);
      final b = _occ('b', minute: 2);
      final result = occurrencesAtSamePoint(a, [a, a2, b]);
      expect(result.map((o) => o.id), ['a2', 'b']);
    });

    test('ponto distante fica de fora', () {
      final a = _occ('a');
      final far = _occ('far', lat: -10.001);
      expect(occurrencesAtSamePoint(a, [a, far]).map((o) => o.id), ['a']);
    });

    test(
      'cópia _cache_ não vira outro grupo e excluir a continuação não aumenta a lista',
      () {
        final owned = _occ(
          'remote-nodulo',
          groupId: 'remote-nodulo',
          minute: 1,
        ).copyWith(remoteId: 'remote-nodulo', category: 'nodulos');
        final cache = _occ(
          'remote-nodulo_cache_producer-1',
          minute: 1,
          category: 'nodulos',
        ).copyWith(remoteId: 'remote-nodulo', cachedByUserId: 'producer-1');
        final insetos = _occ(
          'insetos-1',
          groupId: 'remote-nodulo',
          minute: 8,
          category: 'insetos',
        );

        expect(
          occurrencesAtSamePoint(owned, [
            owned,
            cache,
            insetos,
          ]).map((o) => o.id),
          ['insetos-1'],
        );

        final insetosGone = insetos.copyWith(
          deletedAt: '2026-12-26T13:35:00Z',
          syncStatus: 'deleted_local',
        );
        expect(
          occurrencesAtSamePoint(owned, [
            owned,
            cache,
            insetosGone,
          ]).map((o) => o.id),
          ['remote-nodulo'],
        );
      },
    );

    test('excluída não entra', () {
      final a = _occ('a');
      final gone = _occ('gone', minute: 9).copyWith(deletedAt: '2026-12-02');
      expect(occurrencesAtSamePoint(a, [a, gone]).map((o) => o.id), ['a']);
    });
  });

  testWidgets('sheet lista todas e abre a escolhida', (tester) async {
    final items = [_occ('a', minute: 1), _occ('b', minute: 2)];
    Occurrence? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => OccurrenceSamePointSheet.show(
              context,
              occurrences: items,
              onSelected: (o) => picked = o,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('2 ocorrências neste ponto'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('same_point_a')));
    await tester.pumpAndSettle();
    expect(picked?.id, 'a');
  });
}
