import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/ui/components/map/occurrence_pins.dart';

Occurrence _occ(String id, String category, int minute, {String? groupId}) =>
    Occurrence(
      id: id,
      type: 'Média',
      description: 'x',
      category: category,
      createdAt: DateTime(2026, 1, 1, 10, minute),
      lat: -15.0,
      long: -47.0,
      groupId: groupId,
    );

void main() {
  test('continuações viram um pin só, no registro mais recente', () {
    final result = OccurrencePinGenerator.projectOccurrences([
      _occ('b', 'insetos', 5, groupId: 'a'),
      _occ('a', 'doenca', 1),
    ]);
    expect(result.markers, hasLength(1));
    final marker = result.markers.single;
    expect(marker.id, 'b');
    expect(marker.groupCount, 2);
    expect(marker.isCombined, isTrue);
    expect(marker.groupCategories, ['doenca', 'insetos']);
  });

  test('mesma categoria: conta registros mas não é combinado', () {
    final result = OccurrencePinGenerator.projectOccurrences([
      _occ('a', 'doenca', 1),
      _occ('b', 'doenca', 5, groupId: 'a'),
    ]);
    final marker = result.markers.single;
    expect(marker.groupCount, 2);
    expect(marker.isCombined, isFalse);
  });

  test('cópia _cache_ não gera segundo pino', () {
    final owned = _occ(
      'remote-nodulo',
      'nodulos',
      1,
      groupId: 'remote-nodulo',
    ).copyWith(remoteId: 'remote-nodulo');
    final cache = Occurrence(
      id: 'remote-nodulo_cache_producer-1',
      remoteId: 'remote-nodulo',
      cachedByUserId: 'producer-1',
      type: 'Média',
      description: 'x',
      category: 'nodulos',
      createdAt: DateTime(2026, 1, 1, 10, 1),
      lat: -15.0,
      long: -47.0,
    );
    final result = OccurrencePinGenerator.projectOccurrences([owned, cache]);
    expect(result.markers, hasLength(1));
    expect(result.markers.single.id, 'remote-nodulo');
  });

  test('pins de grupos diferentes continuam separados', () {
    final result = OccurrencePinGenerator.projectOccurrences([
      _occ('a', 'doenca', 1),
      _occ('c', 'doenca', 2),
    ]);
    expect(result.markers, hasLength(2));
  });
}
