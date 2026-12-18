import '../data_sources/drawing_local_store.dart';
import '../../domain/models/drawing_models.dart';
import '../data_sources/drawing_sync_service.dart';

class DrawingRepository {
  final DrawingLocalStore _localStore;
  final DrawingSyncService _syncService;

  DrawingRepository({
    DrawingLocalStore? localStore,
    DrawingSyncService? syncService,
  }) : _localStore = localStore ?? DrawingLocalStore(),
       _syncService = syncService ?? DrawingSyncService();

  Future<void> saveFeature(DrawingFeature feature) async {
    // Check if exists
    final existing = await _localStore.getById(feature.id);
    if (existing != null) {
      await _localStore.update(feature);
    } else {
      await _localStore.insert(feature);
    }
  }

  Future<DrawingFeature?> getFeatureById(String id) async {
    return _localStore.getById(id);
  }

  Future<void> deleteFeature(String id) async {
    await _localStore.delete(id);
  }

  Future<double> getTotalAreaByClienteId(String clienteId) async {
    return _localStore.getTotalAreaByClienteId(clienteId);
  }

  Future<void> updateClientAreaTotal(String clientId, double areaTotal) async {
    await _localStore.updateClientAreaTotal(clientId, areaTotal);
  }

  Future<List<DrawingFeature>> getAllFeatures() async {
    return await _localStore.getAll();
  }

  Future<List<DrawingFeature>> getActiveLinkedMirrors() {
    return _localStore.getActiveLinkedMirrors();
  }

  /// Origens já copiadas para esta conta. Falha ou tabela ausente = vazio.
  Future<Set<String>> loadMaterializedSharedSourceClientIds() async {
    try {
      return await _localStore.loadMaterializedSharedSourceClientIds();
    } catch (_) {
      return {};
    }
  }

  Future<void> deleteLinkedMirrorsForClient(String clientId) {
    return _localStore.deleteLinkedMirrorsForClient(clientId);
  }

  /// Trigger remote synchronization via SyncService
  Future<DrawingSyncResult> sync() async {
    return await _syncService.synchronize();
  }

  Future<void> resolveConflictUseLocal(String id) =>
      _syncService.resolveUseLocal(id);

  Future<void> resolveConflictUseRemote(
    String id,
    DrawingFeature remoteVersion,
  ) => _syncService.resolveUseRemote(id, remoteVersion);

  /// Sets status to pending_sync for all local_only features
  /// Triggered by user action "Sync Now"
  Future<void> markAllForSync() async {
    final all = await _localStore.getAll();
    for (var f in all) {
      if (f.properties.syncStatus == SyncStatus.local_only) {
        final pendingFeature = DrawingFeature(
          id: f.id,
          geometry: f.geometry,
          properties: f.properties.copyWith(
            syncStatus: SyncStatus.pending_sync,
          ),
        );
        await _localStore.update(pendingFeature);
      }
    }
  }
}
