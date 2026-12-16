import 'package:soloforte_app/core/contracts/i_drawing_sync_quota.dart';
import 'package:soloforte_app/core/services/sync_retry_runner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';
import 'drawing_local_store.dart';
import 'drawing_remote_store.dart';
import '../../domain/models/drawing_models.dart';
import '../drawing_sync_quota_gate.dart';

class DrawingSyncResult {
  final List<DrawingFeature> updated;
  final List<DrawingFeature> conflicts;
  final int errors;
  final int quotaOmitted;

  DrawingSyncResult({
    this.updated = const [],
    this.conflicts = const [],
    this.errors = 0,
    this.quotaOmitted = 0,
  });
}

class DrawingSyncService {
  final DrawingLocalStore _localStore;
  final DrawingRemoteStore _remoteStore;
  final TesteExecucaoLocalStore _testeLocalStore;
  final TesteExecucaoRemoteStore _testeRemoteStore;
  final DrawingSyncQuotaGate? _quotaGate;
  final IDrawingSyncQuota? _drawingSyncQuota;
  final IDrawingSyncQuota Function()? _resolveDrawingSyncQuota;
  final SupabaseClient _supabaseForQuota;

  DrawingSyncService({
    DrawingLocalStore? localStore,
    DrawingRemoteStore? remoteStore,
    TesteExecucaoLocalStore? testeLocalStore,
    TesteExecucaoRemoteStore? testeRemoteStore,
    IDrawingSyncQuota? drawingSyncQuota,
    IDrawingSyncQuota Function()? resolveDrawingSyncQuota,
    DrawingSyncQuotaGate? quotaGate,
  }) : _localStore = localStore ?? DrawingLocalStore(),
       _remoteStore = remoteStore ?? DrawingRemoteStore(),
       _testeLocalStore = testeLocalStore ?? TesteExecucaoLocalStore(),
       _testeRemoteStore = testeRemoteStore ?? TesteExecucaoRemoteStore(),
       _quotaGate = quotaGate,
       _drawingSyncQuota = drawingSyncQuota,
       _resolveDrawingSyncQuota = resolveDrawingSyncQuota,
       _supabaseForQuota = Supabase.instance.client;

  static bool isQuotaExceededError(Object error) {
    final normalized = error.toString().toLowerCase();
    return normalized.contains('drawing_sync_quota') ||
        normalized.contains('quota limit') ||
        normalized.contains('quota_exceeded');
  }

  Future<DrawingSyncResult> synchronize() async {
    final resultUpdates = <DrawingFeature>[];
    final resultConflicts = <DrawingFeature>[];
    int errorCount = 0;
    var quotaOmitted = 0;

    final quotaForGate = _drawingSyncQuota ?? _resolveDrawingSyncQuota?.call();
    final gate =
        _quotaGate ??
        (quotaForGate == null
            ? null
            : await DrawingSyncQuotaGate.open(
                quota: quotaForGate,
                localStore: _localStore,
                remoteStore: _remoteStore,
                supabase: _supabaseForQuota,
              ));

    // 1. PUSH: Send pending sync features
    var pending = await _localStore.getPendingSync();
    pending = [
      ...pending,
    ]..sort((a, b) => a.properties.createdAt.compareTo(b.properties.createdAt));

    Map<String, String?> remoteActiveByClient = {};
    Set<String> remoteActiveIds = {};
    var occupiedCount = 0;
    var quotaPrecalcFailed = false;
    if (gate != null && gate.cloudLimit != null) {
      try {
        remoteActiveByClient = await gate.loadRemoteActiveByClient();
        remoteActiveIds = remoteActiveByClient.keys.toSet();
        occupiedCount = await gate.occupancyCount(remoteActiveByClient);
      } catch (error) {
        errorCount++;
        quotaPrecalcFailed = true;
        AppLogger.warning(
          'Drawing quota precalc falhou; novos pushes bloqueados (fail-closed)',
          tag: 'DrawingSync',
          error: error,
        );
      }
    }

    for (var feature in pending) {
      if (gate != null && gate.cloudLimit != null) {
        if (quotaPrecalcFailed &&
            !remoteActiveIds.contains(feature.id) &&
            !(await gate.isExempt(feature))) {
          quotaOmitted++;
          continue;
        }
        final allowed = await gate.allowsPush(
          feature: feature,
          remoteActiveIds: remoteActiveIds,
          occupiedCount: occupiedCount,
        );
        if (!allowed) {
          quotaOmitted++;
          AppLogger.debug(
            'Drawing push omitido — cota na nuvem [id=${feature.id}]',
            tag: 'DrawingSync',
          );
          continue;
        }
      }

      try {
        await _pushRemoteWithQuotaPolicy(feature);
        final isNewRemote =
            !remoteActiveIds.contains(feature.id) && (gate?.cloudLimit != null);
        try {
          final synced = DrawingFeature(
            id: feature.id,
            geometry: feature.geometry,
            properties: feature.properties.copyWith(
              syncStatus: SyncStatus.synced,
              updatedAt: DateTime.now(),
            ),
          );
          await _localStore.update(synced);
          resultUpdates.add(synced);
          if (isNewRemote && gate != null && !(await gate.isExempt(feature))) {
            occupiedCount++;
            remoteActiveIds.add(feature.id);
            remoteActiveByClient[feature.id] = feature.properties.clienteId;
          }
          AppLogger.debug(
            'Drawing push synced [id=${feature.id}]',
            tag: 'DrawingSync',
          );
        } catch (error, stackTrace) {
          errorCount++;
          AppLogger.error(
            'Drawing push remoto concluido, mas persistencia local falhou '
            '[id=${feature.id}]',
            tag: 'DrawingSync',
            error: error,
            stackTrace: stackTrace,
          );
        }
      } catch (error) {
        errorCount++;
        AppLogger.warning(
          'Drawing push falhou; pendencia local preservada [id=${feature.id}]',
          tag: 'DrawingSync',
          error: error,
        );
      }
    }

    // 2. PULL: Fetch remote updates
    List<DrawingFeature> remoteUpdates = const [];
    try {
      remoteUpdates = await SyncRetryRunner.execute(
        operation: () => _remoteStore.fetchUpdates(null),
        tag: 'DrawingSync',
        stage: 'drawing_pull_remote',
      );
    } catch (error) {
      errorCount++;
      AppLogger.warning(
        'Drawing pull skipped after recoverable error; estado local preservado',
        tag: 'DrawingSync',
        error: error,
      );
      return DrawingSyncResult(
        updated: resultUpdates,
        conflicts: resultConflicts,
        errors: errorCount,
        quotaOmitted: quotaOmitted,
      );
    }

    for (var remote in remoteUpdates) {
      final local = await _localStore.getByIdForSync(remote.id);

      if (!remote.properties.ativo) {
        if (local == null) {
          continue;
        }
        try {
          await _localStore.delete(remote.id);
          resultUpdates.add(remote);
        } catch (error, stackTrace) {
          errorCount++;
          AppLogger.error(
            'Drawing pull tombstone persist failed [id=${remote.id}]',
            tag: 'DrawingSync',
            error: error,
            stackTrace: stackTrace,
          );
        }
        continue;
      }

      if (local == null) {
        final owner = await _localStore.ownerOf(remote.id);
        final currentUserId = LocalSessionIdentity.resolveUserId();
        if (owner != null &&
            owner.isNotEmpty &&
            currentUserId.isNotEmpty &&
            owner != currentUserId) {
          try {
            await _localStore.restoreDrawingOwner(
              id: remote.id,
              ownerUserId: currentUserId,
            );
            resultUpdates.add(remote);
          } catch (error, stackTrace) {
            errorCount++;
            AppLogger.error(
              'Drawing pull falhou ao devolver o dono [id=${remote.id}]',
              tag: 'DrawingSync',
              error: error,
              stackTrace: stackTrace,
            );
          }
          continue;
        }
        try {
          final newLocal = DrawingFeature(
            id: remote.id,
            geometry: remote.geometry,
            properties: remote.properties.copyWith(
              syncStatus: SyncStatus.synced,
            ),
          );
          await _localStore.insert(newLocal);
          resultUpdates.add(newLocal);
        } catch (error, stackTrace) {
          errorCount++;
          AppLogger.error(
            'Drawing pull persist failed on insert [id=${remote.id}]',
            tag: 'DrawingSync',
            error: error,
            stackTrace: stackTrace,
          );
        }
      } else {
        // Túmulos locais mais novos que o remoto não voltam como polígono ativo.
        if (!local.properties.ativo &&
            !remote.properties.updatedAt.isAfter(local.properties.updatedAt)) {
          continue;
        }
        if (local.properties.syncStatus != SyncStatus.synced) {
          final conflict = DrawingFeature(
            id: local.id,
            geometry: local.geometry,
            properties: local.properties.copyWith(
              syncStatus: SyncStatus.conflict,
            ),
          );
          try {
            await _localStore.update(conflict);
            resultConflicts.add(conflict);
            AppLogger.warning(
              'Drawing conflict detected [id=${local.id}]',
              tag: 'DrawingSync',
            );
          } catch (error, stackTrace) {
            errorCount++;
            AppLogger.error(
              'Drawing conflict persist failed [id=${local.id}]',
              tag: 'DrawingSync',
              error: error,
              stackTrace: stackTrace,
            );
          }
        } else {
          if (remote.properties.updatedAt.isAfter(local.properties.updatedAt)) {
            try {
              final newLocal = DrawingFeature(
                id: remote.id,
                geometry: remote.geometry,
                properties: remote.properties.copyWith(
                  syncStatus: SyncStatus.synced,
                ),
              );
              await _localStore.update(newLocal);
              resultUpdates.add(newLocal);
            } catch (error, stackTrace) {
              errorCount++;
              AppLogger.error(
                'Drawing pull persist failed on update [id=${remote.id}]',
                tag: 'DrawingSync',
                error: error,
                stackTrace: stackTrace,
              );
            }
          }
        }
      }
    }

    errorCount += await _synchronizeTesteExecucoes();

    AppLogger.debug(
      'Drawing sync finished '
      '[updated=${resultUpdates.length} conflicts=${resultConflicts.length} '
      'errors=$errorCount]',
      tag: 'DrawingSync',
    );

    return DrawingSyncResult(
      updated: resultUpdates,
      conflicts: resultConflicts,
      errors: errorCount,
      quotaOmitted: quotaOmitted,
    );
  }

  Future<void> _pushRemoteWithQuotaPolicy(DrawingFeature feature) async {
    try {
      await SyncRetryRunner.execute(
        operation: () => _remoteStore.push(feature),
        tag: 'DrawingSync',
        stage: 'drawing_push_remote',
        entityId: feature.id,
      );
    } catch (error) {
      if (isQuotaExceededError(error)) {
        AppLogger.warning(
          'Drawing push recusado por cota no servidor [id=${feature.id}]',
          tag: 'DrawingSync',
          error: error,
        );
        rethrow;
      }
      rethrow;
    }
  }

  Future<int> _synchronizeTesteExecucoes() async {
    var errorCount = 0;
    final pending = await _testeLocalStore.getPendingSync();

    for (final row in pending) {
      try {
        await SyncRetryRunner.execute(
          operation: () => _testeRemoteStore.push(row),
          tag: 'DrawingSync',
          stage: 'teste_execucao_push_remote',
          entityId: row.id,
        );
        await _testeLocalStore.update(
          row.copyWith(
            syncStatus: SyncStatus.synced,
            atualizadoEm: DateTime.now(),
          ),
        );
      } catch (error) {
        errorCount++;
        AppLogger.warning(
          'TesteExecucao push falhou; pendencia preservada [id=${row.id}]',
          tag: 'DrawingSync',
          error: error,
        );
      }
    }

    try {
      final remoteRows = await SyncRetryRunner.execute(
        operation: () => _testeRemoteStore.fetchUpdates(null),
        tag: 'DrawingSync',
        stage: 'teste_execucao_pull_remote',
      );
      for (final remote in remoteRows) {
        final local = await _testeLocalStore.getById(remote.id);
        if (local == null) {
          await _testeLocalStore.insert(
            remote.copyWith(syncStatus: SyncStatus.synced),
          );
          continue;
        }
        if (local.syncStatus != SyncStatus.synced &&
            remote.atualizadoEm.isAfter(local.atualizadoEm)) {
          await _testeLocalStore.insert(
            remote.copyWith(syncStatus: SyncStatus.synced),
          );
        } else if (local.syncStatus == SyncStatus.synced &&
            remote.atualizadoEm.isAfter(local.atualizadoEm)) {
          await _testeLocalStore.update(
            remote.copyWith(syncStatus: SyncStatus.synced),
          );
        }
      }
    } catch (error) {
      errorCount++;
      AppLogger.warning(
        'TesteExecucao pull skipped after recoverable error',
        tag: 'DrawingSync',
        error: error,
      );
    }

    return errorCount;
  }

  // Resolve conflict: "Use Local"
  Future<void> resolveUseLocal(String id) async {
    final local = await _localStore.getById(id);
    if (local == null) return;

    // Force push local version as new authority (increment version?)
    // Set status to pending to retry push
    // Increment version to beat remote next time?
    final resolved = DrawingFeature(
      id: local.id,
      geometry: local.geometry,
      properties: local.properties.copyWith(
        syncStatus: SyncStatus.pending_sync,
        updatedAt: DateTime.now(),
        versao: local.properties.versao + 1,
      ),
    );
    await _localStore.update(resolved);
  }

  // Resolve conflict: "Use Remote"
  Future<void> resolveUseRemote(String id, DrawingFeature remoteVersion) async {
    // Overwrite local with remote
    final resolved = DrawingFeature(
      id: remoteVersion.id,
      geometry: remoteVersion.geometry,
      properties: remoteVersion.properties.copyWith(
        syncStatus: SyncStatus.synced,
      ),
    );
    await _localStore.update(resolved);
  }
}
