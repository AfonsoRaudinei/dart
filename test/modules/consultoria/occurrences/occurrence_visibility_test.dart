import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence_visibility.dart';

void main() {
  Occurrence base({String? ownerUserId, String? cachedByUserId}) {
    return Occurrence(
      id: 'occ-1',
      type: 'media',
      description: 'teste',
      createdAt: DateTime.utc(2026),
      ownerUserId: ownerUserId,
      cachedByUserId: cachedByUserId,
    );
  }

  test('dono edita; user_id de outro não', () {
    expect(
      OccurrenceVisibility.isEditableByCurrentUser(
        base(ownerUserId: 'a'),
        'a',
      ),
      isTrue,
    );
    expect(
      OccurrenceVisibility.isEditableByCurrentUser(
        base(ownerUserId: 'autor'),
        'outro',
      ),
      isFalse,
    );
  });

  test('cópia de vínculo não edita nem abre relatório', () {
    expect(
      OccurrenceVisibility.isEditableByCurrentUser(
        base(ownerUserId: 'consultor', cachedByUserId: 'produtor'),
        'produtor',
      ),
      isFalse,
    );
  });
}