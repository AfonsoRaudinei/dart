import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';

const Duration kNdviCacheTtl = Duration(hours: 24);

/// Situação do cache de um talhão frente à geometria, ao plano e ao TTL.
enum NdviCacheStatus {
  fresh,

  /// Passou do TTL. As imagens continuam corretas, só podem faltar cenas novas.
  expired,

  /// Mudou entre padrão e Ouro, ou a versão da imagem. As salvas continuam no
  /// lugar certo.
  tierChanged,

  /// Outra geometria, ou origem desconhecida: a imagem não serve para o mapa.
  originChanged,
}

/// Controla TTL e validade do cache NDVI por talhão.
abstract interface class NdviCachePolicy {
  Future<NdviCacheStatus> check(String fieldId, String originFingerprint);

  Future<void> markSynced(String fieldId, String originFingerprint);

  Future<void> clear(String fieldId);

  Future<void> retargetField(String fromFieldId, String toFieldId);
}

String ndviOriginFingerprint(FieldSummary summary) {
  final bbox = summary.bbox?.join(',') ?? '';
  final geometry = summary.geometry ?? '';
  return '$bbox|$geometry';
}

/// `_v2`: imagem com a nuvem descontada. A antiga conta como outro tier, então
/// é trocada na próxima conexão e, sem rede, continua na tela com aviso.
const _standardTierSuffix = '|standard_v2';
const _refinedTierSuffix = '|refined_v2';
const _legacyTierSuffixes = ['|standard', '|refined'];

String _spectralIndexSuffix(NdviSpectralIndex index) {
  if (index == NdviSpectralIndex.ndvi) return '';
  return '|idx_${index.wire}';
}

const _spectralIndexSuffixes = ['|idx_ndre', '|idx_ndmi'];

String _stripSpectralIndexSuffix(String fingerprint) {
  for (final suffix in _spectralIndexSuffixes) {
    if (fingerprint.endsWith(suffix)) {
      return fingerprint.substring(0, fingerprint.length - suffix.length);
    }
  }
  return fingerprint;
}

/// Tier no fingerprint invalida cache ao mudar entitlement Ouro ↔ padrão.
/// [refined] nulo = plano ainda não resolvido: o fingerprint sai sem tier.
/// [spectralIndex] separa cache NDVI / NDRE / NDMI (ADR-042).
String ndviOriginFingerprintWithTier(
  FieldSummary summary,
  bool? refined, {
  NdviSpectralIndex spectralIndex = NdviSpectralIndex.ndvi,
}) {
  final origin = ndviOriginFingerprint(summary);
  final withTier = refined == null
      ? origin
      : '$origin${refined ? _refinedTierSuffix : _standardTierSuffix}';
  return '$withTier${_spectralIndexSuffix(spectralIndex)}';
}

NdviSpectralIndex _spectralIndexFromFingerprint(String fingerprint) {
  for (final suffix in _spectralIndexSuffixes) {
    if (fingerprint.endsWith(suffix)) {
      return NdviSpectralIndex.fromWire(
        suffix.replaceFirst('|idx_', ''),
      );
    }
  }
  return NdviSpectralIndex.ndvi;
}

({String origin, String? tier}) _splitFingerprint(String fingerprint) {
  final withoutIndex = _stripSpectralIndexSuffix(fingerprint);
  for (final suffix in const [
    _standardTierSuffix,
    _refinedTierSuffix,
    ..._legacyTierSuffixes,
  ]) {
    if (withoutIndex.endsWith(suffix)) {
      return (
        origin: withoutIndex.substring(0, withoutIndex.length - suffix.length),
        tier: suffix,
      );
    }
  }
  return (origin: withoutIndex, tier: null);
}

String _spectralSuffixFromFingerprint(String fingerprint) {
  for (final suffix in _spectralIndexSuffixes) {
    if (fingerprint.endsWith(suffix)) return suffix;
  }
  return '';
}

NdviCacheStatus _resolveStatus({
  required String? storedFingerprint,
  required DateTime? syncedAt,
  required String currentFingerprint,
  required DateTime now,
  required Duration ttl,
}) {
  if (storedFingerprint == null || syncedAt == null) {
    return NdviCacheStatus.originChanged;
  }
  if (_spectralSuffixFromFingerprint(storedFingerprint) !=
      _spectralSuffixFromFingerprint(currentFingerprint)) {
    return NdviCacheStatus.originChanged;
  }
  final stored = _splitFingerprint(storedFingerprint);
  final current = _splitFingerprint(currentFingerprint);
  if (stored.origin != current.origin) return NdviCacheStatus.originChanged;
  if (_spectralIndexFromFingerprint(storedFingerprint) !=
      _spectralIndexFromFingerprint(currentFingerprint)) {
    return NdviCacheStatus.originChanged;
  }
  // Plano carregando ou offline não é troca de plano.
  if (stored.tier != null &&
      current.tier != null &&
      stored.tier != current.tier) {
    return NdviCacheStatus.tierChanged;
  }
  return now.difference(syncedAt) > ttl
      ? NdviCacheStatus.expired
      : NdviCacheStatus.fresh;
}

/// Sem plano resolvido, mantém o tier já gravado para a mesma geometria.
String _fingerprintToStore(String? stored, String current) {
  if (stored == null || _splitFingerprint(current).tier != null) return current;
  return _splitFingerprint(stored).origin == current ? stored : current;
}

class PreferencesNdviCachePolicy implements NdviCachePolicy {
  PreferencesNdviCachePolicy(this._prefs);

  final PreferencesService _prefs;

  String _fingerprintKey(String fieldId) => 'ndvi_fp_$fieldId';
  String _syncedAtKey(String fieldId) => 'ndvi_sync_$fieldId';

  @override
  Future<NdviCacheStatus> check(
    String fieldId,
    String originFingerprint,
  ) async {
    return _resolveStatus(
      storedFingerprint: _prefs.getString(_fingerprintKey(fieldId)),
      syncedAt: DateTime.tryParse(
        _prefs.getString(_syncedAtKey(fieldId)) ?? '',
      ),
      currentFingerprint: originFingerprint,
      now: DateTime.now(),
      ttl: kNdviCacheTtl,
    );
  }

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {
    final key = _fingerprintKey(fieldId);
    await _prefs.setString(
      key,
      _fingerprintToStore(_prefs.getString(key), originFingerprint),
    );
    await _prefs.setString(
      _syncedAtKey(fieldId),
      DateTime.now().toIso8601String(),
    );
  }

  @override
  Future<void> clear(String fieldId) async {
    await _prefs.remove(_fingerprintKey(fieldId));
    await _prefs.remove(_syncedAtKey(fieldId));
  }

  @override
  Future<void> retargetField(String fromFieldId, String toFieldId) async {
    if (fromFieldId.isEmpty ||
        toFieldId.isEmpty ||
        fromFieldId == toFieldId) {
      return;
    }
    final destFp = _prefs.getString(_fingerprintKey(toFieldId));
    final destSync = _prefs.getString(_syncedAtKey(toFieldId));
    if (destFp == null || destSync == null) {
      final srcFp = _prefs.getString(_fingerprintKey(fromFieldId));
      final srcSync = _prefs.getString(_syncedAtKey(fromFieldId));
      if (srcFp != null) {
        await _prefs.setString(_fingerprintKey(toFieldId), srcFp);
      }
      if (srcSync != null) {
        await _prefs.setString(_syncedAtKey(toFieldId), srcSync);
      }
    }
    await clear(fromFieldId);
  }
}

/// Política em memória para testes unitários.
class InMemoryNdviCachePolicy implements NdviCachePolicy {
  final Map<String, String> fingerprints = {};
  final Map<String, DateTime> syncedAt = {};
  Duration ttl = kNdviCacheTtl;
  DateTime Function() clock = DateTime.now;

  @override
  Future<NdviCacheStatus> check(
    String fieldId,
    String originFingerprint,
  ) async {
    return _resolveStatus(
      storedFingerprint: fingerprints[fieldId],
      syncedAt: syncedAt[fieldId],
      currentFingerprint: originFingerprint,
      now: clock(),
      ttl: ttl,
    );
  }

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {
    fingerprints[fieldId] = _fingerprintToStore(
      fingerprints[fieldId],
      originFingerprint,
    );
    syncedAt[fieldId] = clock();
  }

  @override
  Future<void> clear(String fieldId) async {
    fingerprints.remove(fieldId);
    syncedAt.remove(fieldId);
  }

  @override
  Future<void> retargetField(String fromFieldId, String toFieldId) async {
    if (fromFieldId.isEmpty ||
        toFieldId.isEmpty ||
        fromFieldId == toFieldId) {
      return;
    }
    if (!fingerprints.containsKey(toFieldId) &&
        fingerprints.containsKey(fromFieldId)) {
      fingerprints[toFieldId] = fingerprints[fromFieldId]!;
    }
    if (!syncedAt.containsKey(toFieldId) && syncedAt.containsKey(fromFieldId)) {
      syncedAt[toFieldId] = syncedAt[fromFieldId]!;
    }
    await clear(fromFieldId);
  }
}
