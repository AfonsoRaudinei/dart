import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/domain/soy_manejo_schedule.dart';
import '../../../core/network/network_policy.dart';
import '../../../core/services/sync_status_contract.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/utils/app_logger.dart';
import 'farm_soy_manejo_params_store.dart';

class FarmSoyManejoParamsSync {
  FarmSoyManejoParamsSync(this._supabase, this._store);

  final SupabaseClient _supabase;
  final FarmSoyManejoParamsStore _store;

  static const _table = 'farm_soy_manejo_params';
  static const _tag = 'FarmSoyManejoParamsSync';

  Future<void> syncNow() async {
    if (!NetworkPolicy.allowRemoteSync) return;
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty || _supabase.auth.currentSession == null) return;

    await pushPending();
    await pull(userId);
  }

  Future<void> pushPending() async {
    final pending = await _store.pending();
    for (final row in pending) {
      try {
        await _supabase.from(_table).upsert({
          'id': row.id,
          'farm_id': row.farmId,
          'user_id': row.userId,
          'emergencia_dias': row.params.emergenciaDias,
          'pos_emergente_dias': row.params.posEmergenteDias,
          'fung_primeiro_dias': row.params.fungPrimeiroDias,
          'fung_intervalo_dias': row.params.fungIntervaloDias,
          'colheita_antecipacao_dias': row.params.colheitaAntecipacaoDias,
          'updated_at': row.updatedAt.toUtc().toIso8601String(),
          'sync_status': SyncStatusContract.synced,
        }, onConflict: 'user_id,farm_id');
        final synced = await _store.findForFarm(
          userId: row.userId,
          farmId: row.farmId,
        );
        await _store.markSynced(synced?.id ?? row.id);
      } catch (error) {
        AppLogger.warning(
          'Falha ao enviar parâmetros da fazenda ${row.farmId}',
          tag: _tag,
          error: error,
        );
      }
    }
  }

  Future<void> pull(String userId) async {
    try {
      final rows = await _supabase
          .from(_table)
          .select()
          .eq('user_id', userId);
      for (final raw in rows) {
        final map = Map<String, dynamic>.from(raw);
        final remote = FarmSoyManejoParamsRow(
          id: map['id'].toString(),
          farmId: map['farm_id'].toString(),
          userId: map['user_id'].toString(),
          params: SoyManejoParams(
            emergenciaDias: map['emergencia_dias'] as int? ?? 5,
            posEmergenteDias: map['pos_emergente_dias'] as int? ?? 25,
            fungPrimeiroDias: map['fung_primeiro_dias'] as int? ?? 5,
            fungIntervaloDias: map['fung_intervalo_dias'] as int? ?? 15,
            colheitaAntecipacaoDias:
                map['colheita_antecipacao_dias'] as int? ?? 5,
          ),
          updatedAt: DateTime.parse(map['updated_at'].toString()),
          syncStatus: SyncStatusContract.synced,
        );
        await _store.upsertRemote(remote);
      }
    } catch (error) {
      AppLogger.warning(
        'Falha ao baixar parâmetros de manejo da soja',
        tag: _tag,
        error: error,
      );
    }
  }
}