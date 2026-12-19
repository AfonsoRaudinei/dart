import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';

void main() {
  const summary = FieldSummary(
    id: 'F1',
    farmId: 'farm',
    name: 'Talhao',
    bbox: [-47.1, -22.1, -47.0, -22.0],
    geometry: '{"type":"Polygon","coordinates":[]}',
  );

  test('fingerprint com tier standard e refined difere', () {
    final base = ndviOriginFingerprint(summary);
    final standard = ndviOriginFingerprintWithTier(summary, false);
    final refined = ndviOriginFingerprintWithTier(summary, true);

    expect(standard, '$base|standard_v2');
    expect(refined, '$base|refined_v2');
    expect(standard, isNot(refined));
  });

  test('imagem de antes do desconto de nuvem é trocada, não descartada', () async {
    final base = ndviOriginFingerprint(summary);
    for (final (legacy, refined) in [('|standard', false), ('|refined', true)]) {
      final policy = InMemoryNdviCachePolicy()
        ..fingerprints['F1'] = '$base$legacy'
        ..syncedAt['F1'] = DateTime.now();

      final current = ndviOriginFingerprintWithTier(summary, refined);
      expect(await policy.check('F1', current), NdviCacheStatus.tierChanged);

      await policy.markSynced('F1', current);
      expect(await policy.check('F1', current), NdviCacheStatus.fresh);
    }
  });
}
