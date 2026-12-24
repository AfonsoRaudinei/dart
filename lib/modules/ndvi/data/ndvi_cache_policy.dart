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

  String _fingerprintKey(String fieldId, NdviSpectralIndex index) =>
      'ndvi_fp_${fieldId}_${index.wire}';

  String _syncedAtKey(String fieldId, NdviSpectralIndex index) =>
      'ndvi_sync_${fieldId}_${index.wire}';

  /// Chaves sem índice, gravadas antes da v65.
  String _legacyFingerprintKey(String fieldId) => 'ndvi_fp_$fieldId';

  String _legacySyncedAtKey(String fieldId) => 'ndvi_sync_$fieldId';

  /// A chave antiga guardava só o último índice sincronizado; o sufixo do
  /// fingerprint diz qual. O par vai para a chave desse índice, se ela estiver
  /// vazia, e a antiga é removida para não voltar depois de uma invalidação.
  Future<void> _adoptLegacyKeys(String fieldId) async {
    final fingerprint = _prefs.getString(_legacyFingerprintKey(fieldId));
    final syncedAt = _prefs.getString(_legacySyncedAtKey(fieldId));
    if (fingerprint == null && syncedAt == null) return;

    // Sem await entre as escritas: outra leitura não vê o par pela metade.
    final writes = <Future<bool>>[];
    if (fingerprint != null && syncedAt != null) {
      final index = _spectralIndexFromFingerprint(fingerprint);
      if (_prefs.getString(_fingerprintKey(fieldId, index)) == null) {
        writes
          ..add(
            _prefs.setString(_fingerprintKey(fieldId, index), fingerprint),
          )
          ..add(_prefs.setString(_syncedAtKey(fieldId, index), syncedAt));
      }
    }
    writes.addAll(_removeLegacyKeys(fieldId));
    await Future.wait(writes);
  }

  List<Future<bool>> _removeLegacyKeys(String fieldId) => [
    _prefs.remove(_legacyFingerprintKey(fieldId)),
    _prefs.remove(_legacySyncedAtKey(fieldId)),
  ];

  @override
  Future<NdviCacheStatus> check(
    String fieldId,
    String originFingerprint,
  ) async {
    await _adoptLegacyKeys(fieldId);
    final index = _spectralIndexFromFingerprint(originFingerprint);
    return _resolveStatus(
      storedFingerprint: _prefs.getString(_fingerprintKey(fieldId, index)),
      syncedAt: DateTime.tryParse(
        _prefs.getString(_syncedAtKey(fieldId, index)) ?? '',
      ),
      currentFingerprint: originFingerprint,
      now: DateTime.now(),
      ttl: kNdviCacheTtl,
    );
  }

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {
    await _adoptLegacyKeys(fieldId);
    final index = _spectralIndexFromFingerprint(originFingerprint);
    final key = _fingerprintKey(fieldId, index);
    await _prefs.setString(
      key,
      _fingerprintToStore(_prefs.getString(key), originFingerprint),
    );
    await _prefs.setString(
      _syncedAtKey(fieldId, index),
      DateTime.now().toIso8601String(),
    );
  }

  @override
  Future<void> clear(String fieldId) async {
    await Future.wait(_removeLegacyKeys(fieldId));
    for (final index in NdviSpectralIndex.values) {
      await _prefs.remove(_fingerprintKey(fieldId, index));
      await _prefs.remove(_syncedAtKey(fieldId, index));
    }
  }

  @override
  Future<void> retargetField(String fromFieldId, String toFieldId) async {
    if (fromFieldId.isEmpty ||
        toFieldId.isEmpty ||
        fromFieldId == toFieldId) {
      return;
    }
    await _adoptLegacyKeys(fromFieldId);
    await _adoptLegacyKeys(toFieldId);
    for (final index in NdviSpectralIndex.values) {
      final destFp = _prefs.getString(_fingerprintKey(toFieldId, index));
      final destSync = _prefs.getString(_syncedAtKey(toFieldId, index));
      if (destFp != null && destSync != null) continue;
      final srcFp = _prefs.getString(_fingerprintKey(fromFieldId, index));
      final srcSync = _prefs.getString(_syncedAtKey(fromFieldId, index));
      if (srcFp != null) {
        await _prefs.setString(_fingerprintKey(toFieldId, index), srcFp);
      }
      if (srcSync != null) {
        await _prefs.setString(_syncedAtKey(toFieldId, index), srcSync);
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

  String _memKey(String fieldId, String originFingerprint) =>
      '$fieldId|${_spectralIndexFromFingerprint(originFingerprint).wire}';

  @override
  Future<NdviCacheStatus> check(
    String fieldId,
    String originFingerprint,
  ) async {
    final key = _memKey(fieldId, originFingerprint);
    return _resolveStatus(
      storedFingerprint: fingerprints[key],
      syncedAt: syncedAt[key],
      currentFingerprint: originFingerprint,
      now: clock(),
      ttl: ttl,
    );
  }

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {
    final key = _memKey(fieldId, originFingerprint);
    fingerprints[key] = _fingerprintToStore(
      fingerprints[key],
      originFingerprint,
    );
    syncedAt[key] = clock();
  }

  @override
  Future<void> clear(String fieldId) async {
  for (final index in NdviSpectralIndex.values) {
      final suffix = '$fieldId|${index.wire}';
      fingerprints.remove(suffix);
      syncedAt.remove(suffix);
    }
  }

  @override
  Future<void> retargetField(String fromFieldId, String toFieldId) async {
    if (fromFieldId.isEmpty ||
        toFieldId.isEmpty ||
        fromFieldId == toFieldId) {
      return;
    }
    for (final index in NdviSpectralIndex.values) {
      final from = '$fromFieldId|${index.wire}';
      final to = '$toFieldId|${index.wire}';
      if (!fingerprints.containsKey(to) && fingerprints.containsKey(from)) {
        fingerprints[to] = fingerprints[from]!;
      }
      if (!syncedAt.containsKey(to) && syncedAt.containsKey(from)) {
        syncedAt[to] = syncedAt[from]!;
      }
    }
    await clear(fromFieldId);
  }
}
