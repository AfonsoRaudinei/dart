import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';

const Duration kNdviCacheTtl = Duration(hours: 24);

/// Controla TTL e invalidação do cache NDVI por talhão.
abstract interface class NdviCachePolicy {
  Future<bool> shouldInvalidate(String fieldId, String originFingerprint);

  Future<void> markSynced(String fieldId, String originFingerprint);

  Future<void> clear(String fieldId);

  Future<void> retargetField(String fromFieldId, String toFieldId);
}

String ndviOriginFingerprint(FieldSummary summary) {
  final bbox = summary.bbox?.join(',') ?? '';
  final geometry = summary.geometry ?? '';
  return '$bbox|$geometry';
}

/// Tier no fingerprint invalida cache ao mudar entitlement Ouro ↔ padrão.
String ndviOriginFingerprintWithTier(FieldSummary summary, bool refined) {
  final tier = refined ? 'refined' : 'standard';
  return '${ndviOriginFingerprint(summary)}|$tier';
}

class PreferencesNdviCachePolicy implements NdviCachePolicy {
  PreferencesNdviCachePolicy(this._prefs);

  final PreferencesService _prefs;

  String _fingerprintKey(String fieldId) => 'ndvi_fp_$fieldId';
  String _syncedAtKey(String fieldId) => 'ndvi_sync_$fieldId';

  @override
  Future<bool> shouldInvalidate(String fieldId, String originFingerprint) async {
    final storedFingerprint = _prefs.getString(_fingerprintKey(fieldId));
    final syncedAtRaw = _prefs.getString(_syncedAtKey(fieldId));
    if (storedFingerprint == null || syncedAtRaw == null) return true;
    if (storedFingerprint != originFingerprint) return true;

    final syncedAt = DateTime.tryParse(syncedAtRaw);
    if (syncedAt == null) return true;
    return DateTime.now().difference(syncedAt) > kNdviCacheTtl;
  }

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {
    await _prefs.setString(_fingerprintKey(fieldId), originFingerprint);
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
  Future<bool> shouldInvalidate(String fieldId, String originFingerprint) async {
    final storedFingerprint = fingerprints[fieldId];
    final synced = syncedAt[fieldId];
    if (storedFingerprint == null || synced == null) return true;
    if (storedFingerprint != originFingerprint) return true;
    return clock().difference(synced) > ttl;
  }

  @override
  Future<void> markSynced(String fieldId, String originFingerprint) async {
    fingerprints[fieldId] = originFingerprint;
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
