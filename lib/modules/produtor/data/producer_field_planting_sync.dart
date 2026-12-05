import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/sync_status_contract.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/utils/app_logger.dart';
import 'producer_field_planting_store.dart';

class ProducerFieldPlantingSync {
  ProducerFieldPlantingSync(this._supabase, this._store);

  final SupabaseClient _supabase;
  final ProducerFieldPlantingStore _store;

  static const _table = 'producer_field_plantings';
  static const _tag = 'ProducerFieldPlantingSync';

  /// Baixa antes de enviar: o que é mais novo na nuvem não é sobrescrito.
  Future<void> syncNow() async {
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty || _supabase.auth.currentSession == null) return;

    try {
      final rows = await _supabase.from(_table).select().eq('user_id', userId);
      for (final raw in rows) {
        await _store.upsertRemote(
          ProducerFieldPlanting.fromMap(
            Map<String, Object?>.from(raw),
            syncStatus: SyncStatusContract.synced,
          ),
        );
      }
    } catch (error) {
      AppLogger.warning(
        'Falha ao baixar o plantio do produtor',
        tag: _tag,
        error: error,
      );
      return;
    }

    for (final row in await _store.pending(userId)) {
      try {
        await _supabase
            .from(_table)
            .upsert(row.toRemoteMap(), onConflict: 'user_id,field_id');
        await _store.markSynced(row);
      } catch (error) {
        AppLogger.warning(
          'Falha ao enviar o plantio do talhão ${row.fieldId}',
          tag: _tag,
          error: error,
        );
      }
    }
  }
}
