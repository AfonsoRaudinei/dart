import 'package:soloforte_app/core/contracts/i_drawing_sync_quota.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/drawing_models.dart';
import 'data_sources/drawing_local_store.dart';
import 'data_sources/drawing_remote_store.dart';
import 'drawing_sync_quota_exemptions.dart';

/// Ordem de push e ocupação (ADR-066 §4) — sem importar `planos/`.
class DrawingSyncQuotaGate {
  DrawingSyncQuotaGate({
    required IDrawingSyncQuota quota,
    required DrawingLocalStore localStore,
    required DrawingRemoteStore remoteStore,
    required DrawingSyncQuotaExemptions exemptions,
  }) : _quota = quota,
       _localStore = localStore,
       _remoteStore = remoteStore,
       _exemptions = exemptions;

  static Future<DrawingSyncQuotaGate> open({
    required IDrawingSyncQuota quota,
    required DrawingLocalStore localStore,
    required DrawingRemoteStore remoteStore,
    SupabaseClient? supabase,
  }) async {
    final exemptions = await DrawingSyncQuotaExemptions.loadForCurrentUser(
      supabase: supabase,
    );
    return DrawingSyncQuotaGate(
      quota: quota,
      localStore: localStore,
      remoteStore: remoteStore,
      exemptions: exemptions,
    );
  }

  final IDrawingSyncQuota _quota;
  final DrawingLocalStore _localStore;
  final DrawingRemoteStore _remoteStore;
  final DrawingSyncQuotaExemptions _exemptions;

  int? get cloudLimit => _quota.cloudTalhaoLimit;

  Future<bool> isExempt(DrawingFeature feature) => _exemptions.isExempt(
    drawingId: feature.id,
    clienteId: feature.properties.clienteId,
  );

  Future<Map<String, String?>> loadRemoteActiveByClient() async {
    final remote = await _remoteStore.fetchUpdates(null);
    return {
      for (final f in remote)
        if (f.properties.ativo) f.id: f.properties.clienteId,
    };
  }

  Future<Set<String>> loadLocalSyncedIds() async {
    return _localStore.listSyncedActiveDrawingIds();
  }

  Future<int> occupancyCount(Map<String, String?> remoteActiveByClient) async {
    final localSynced = await loadLocalSyncedIds();
    var count = 0;
    for (final entry in remoteActiveByClient.entries) {
      if (await _exemptions.isExempt(
        drawingId: entry.key,
        clienteId: entry.value,
      )) {
        continue;
      }
      count++;
    }
    for (final id in localSynced) {
      if (remoteActiveByClient.containsKey(id)) continue;
      final local = await _localStore.getByIdForSync(id);
      final clienteId = local?.properties.clienteId;
      if (await _exemptions.isExempt(
        drawingId: id,
        clienteId: clienteId,
      )) {
        continue;
      }
      count++;
    }
    return count;
  }

  /// `true` = pode tentar push; `false` = omitir (permanece pendente).
  Future<bool> allowsPush({
    required DrawingFeature feature,
    required Set<String> remoteActiveIds,
    required int occupiedCount,
  }) async {
    if (await isExempt(feature)) return true;
    final limit = cloudLimit;
    if (limit == null) return true;
    if (remoteActiveIds.contains(feature.id)) return true;
    if (limit == 0) return false;
    return occupiedCount < limit;
  }
}