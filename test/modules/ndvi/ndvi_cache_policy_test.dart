import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/data/ndvi_cache_policy.dart';

void main() {
  const summary = FieldSummary(
    id: 'F1',
    farmId: 'farm',
    name: 'Talhao',
    bbox: [-47.1, -22.1, -47.0, -22.0],
    geometry: '{"type":"Polygon","coordinates":[]}',
  );

  test('fingerprint difere entre NDVI, NDRE e NDMI', () {
    final ndvi = ndviOriginFingerprintWithTier(summary, false);
    final ndre = ndviOriginFingerprintWithTier(
      summary,
      false,
      spectralIndex: NdviSpectralIndex.ndre,
    );
    final ndmi = ndviOriginFingerprintWithTier(
      summary,
      false,
      spectralIndex: NdviSpectralIndex.ndmi,
    );
    expect(ndre, '$ndvi|idx_ndre');
    expect(ndmi, '$ndvi|idx_ndmi');
    expect(ndvi, isNot(ndre));
    expect(ndvi, isNot(ndmi));
  });

  test('trocar índice invalida cache da mesma geometria', () async {
    final policy = InMemoryNdviCachePolicy();
    final ndvi = ndviOriginFingerprintWithTier(summary, false);
    await policy.markSynced('F1', ndvi);
    final ndre = ndviOriginFingerprintWithTier(
      summary,
      false,
      spectralIndex: NdviSpectralIndex.ndre,
    );
    expect(await policy.check('F1', ndre), NdviCacheStatus.originChanged);
  });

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
        ..fingerprints['F1|ndvi'] = '$base$legacy'
        ..syncedAt['F1|ndvi'] = DateTime.now();

      final current = ndviOriginFingerprintWithTier(summary, refined);
      expect(await policy.check('F1', current), NdviCacheStatus.tierChanged);

      await policy.markSynced('F1', current);
      expect(await policy.check('F1', current), NdviCacheStatus.fresh);
    }
  });
}
