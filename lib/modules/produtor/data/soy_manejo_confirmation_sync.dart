import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/network_policy.dart';
import '../../../core/services/sync_status_contract.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/utils/app_logger.dart';
import 'soy_manejo_confirmation_store.dart';

const _table = 'soy_manejo_confirmations';
const _tag = 'SoyManejoConfirmationSync';

/// Envia e baixa as confirmações. A RLS limita o que cada lado enxerga.
class SoyManejoConfirmationSync {
  SoyManejoConfirmationSync(this._supabase, this._store);

  final SupabaseClient _supabase;
  final SoyManejoConfirmationStore _store;

  Future<void> syncNow() async {
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty || _supabase.auth.currentSession == null) return;
    await pushPending(userId);
    await pull(userId);
  }

  Future<void> pushPending(String userId) async {
    for (final record in await _store.pending(userId)) {
      try {
        // Só insere: reenviar a mesma resposta não altera nada no servidor.
        // Nome e papel são preenchidos pelo servidor.
        await NetworkPolicy.withTimeout(
          () async => _supabase
              .from(_table)
              .upsert(
                {
                  'id': record.id,
                  'drawing_id': record.fieldId,
                  'cycle_key': record.cycleKey,
                  'stage': record.stage,
                  'done': record.done,
                  'done_date': record.doneDate,
                  'reason': record.reason,
                  'answered_by': record.answeredBy,
                  'answered_at': record.answeredAt.toUtc().toIso8601String(),
                },
                onConflict: 'id',
                ignoreDuplicates: true,
              ),
        );
        await _store.markStatus(userId, record.id, SyncStatusContract.synced);
      } catch (error) {
        await _store.markStatus(
          userId,
          record.id,
          SyncStatusContract.syncError,
        );
        AppLogger.warning(
          'Falha ao enviar confirmação de manejo',
          tag: _tag,
          error: error,
        );
      }
    }
  }

  Future<void> pull(String userId) async {
    try {
      final rows = await NetworkPolicy.withTimeout(
        () async => _supabase.from(_table).select(),
      );
      for (final row in rows) {
        await _store.upsertRemote(
          userId,
          soyManejoConfirmationFromRow(Map<String, Object?>.from(row)),
        );
      }
    } catch (error) {
      AppLogger.warning(
        'Falha ao baixar confirmações de manejo',
        tag: _tag,
        error: error,
      );
    }
  }
}
