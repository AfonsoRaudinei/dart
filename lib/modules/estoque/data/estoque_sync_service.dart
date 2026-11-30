import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/network/network_policy.dart';
import '../../../core/services/sync_status_contract.dart';
import '../../../core/session/local_session_identity.dart';
import '../../../core/utils/app_logger.dart';

/// Push com tombstone e pull LWW das duas tabelas do estoque. ADR-067.
///
/// Sem JWT: no-op.
class EstoqueSyncService {
  EstoqueSyncService({
    SupabaseClient? supabase,
    String? Function()? currentUserId,
    DatabaseHelper? dbHelper,
  }) : _supabase = supabase,
       _currentUserId = currentUserId,
       _dbHelper = dbHelper ?? DatabaseHelper.instance;

  final SupabaseClient? _supabase;
  final String? Function()? _currentUserId;
  final DatabaseHelper _dbHelper;

  static const tag = 'EstoqueSync';

  static const tabelas = <String>['estoque_itens', 'estoque_movimentos'];

  static const colunas = <String, Set<String>>{
    'estoque_itens': {
      'id',
      'user_id',
      'nome',
      'tipo',
      'unidade',
      'validade',
      'indicacao',
      'dose',
      'valor_unitario',
      'observacao',
      'created_at',
      'updated_at',
      'deleted_at',
      'sync_status',
    },
    'estoque_movimentos': {
      'id',
      'user_id',
      'item_id',
      'direcao',
      'quantidade',
      'data',
      'valor_total',
      'observacao',
      'created_at',
      'updated_at',
      'deleted_at',
      'sync_status',
    },
  };

  Future<void> syncNow() async {
    final userId = _resolveUserId();
    final client = _supabase;
    if (userId.isEmpty || client == null) return;
    if (client.auth.currentSession == null) return;

    try {
      await _push(client, userId);
    } catch (error, stackTrace) {
      AppLogger.error(
        'EstoqueSync push interrompido',
        tag: tag,
        error: error,
        stackTrace: stackTrace,
      );
    }
    try {
      await _pull(client, userId);
    } catch (error, stackTrace) {
      AppLogger.error(
        'EstoqueSync pull interrompido',
        tag: tag,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  String _resolveUserId() {
    final resolve = _currentUserId;
    if (resolve != null) return (resolve() ?? '').trim();
    return LocalSessionIdentity.resolveUserId(allowLastKnown: false).trim();
  }

  Future<void> _push(SupabaseClient client, String userId) async {
    final db = await _dbHelper.database;
    for (final table in tabelas) {
      final pending = await db.query(
        table,
        where: 'user_id = ? AND sync_status IN (?, ?)',
        whereArgs: [
          userId,
          SyncStatusContract.pendingSync,
          SyncStatusContract.localOnly,
        ],
      );
      for (final row in pending) {
        try {
          final payload = rowToRemote(table, row);
          await NetworkPolicy.withTimeout(
            () => client.from(table).upsert(payload, onConflict: 'id'),
          );
          await db.update(
            table,
            {'sync_status': SyncStatusContract.synced},
            where: 'id = ? AND user_id = ?',
            whereArgs: [row['id'], userId],
          );
        } catch (error, stackTrace) {
          AppLogger.warning(
            'Falha ao enviar $table ${row['id']}',
            tag: tag,
            error: error,
          );
          AppLogger.debug('$stackTrace', tag: tag);
        }
      }
    }
  }

  Future<void> _pull(SupabaseClient client, String userId) async {
    final db = await _dbHelper.database;
    for (final table in tabelas) {
      final remoteRows = await NetworkPolicy.withTimeout(
        () => client.from(table).select().eq('user_id', userId),
      );
      for (final raw in remoteRows) {
        final pulled = remoteToLocal(table, Map<String, dynamic>.from(raw));
        final id = pulled['id'];
        final localRows = await db.query(
          table,
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        final local = localRows.isEmpty ? null : localRows.first;
        final merged = mergePulled(local: local, pulled: pulled);
        if (merged == null) continue;
        await db.insert(
          table,
          merged,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    }
  }

  static Map<String, dynamic> rowToRemote(
    String table,
    Map<String, Object?> local,
  ) {
    final allowed = colunas[table];
    if (allowed == null) {
      throw ArgumentError.value(
        table,
        'table',
        'tabela de estoque desconhecida',
      );
    }
    final payload = <String, dynamic>{};
    for (final key in allowed) {
      if (!local.containsKey(key)) continue;
      payload[key] = key == 'sync_status'
          ? SyncStatusContract.synced
          : local[key];
    }
    return payload;
  }

  static Map<String, Object?> remoteToLocal(
    String table,
    Map<String, dynamic> remote,
  ) {
    final allowed = colunas[table];
    if (allowed == null) {
      throw ArgumentError.value(
        table,
        'table',
        'tabela de estoque desconhecida',
      );
    }
    final local = <String, Object?>{};
    for (final key in allowed) {
      if (!remote.containsKey(key) && key != 'sync_status') continue;
      local[key] = key == 'sync_status'
          ? SyncStatusContract.synced
          : _escalar(key, remote[key]);
    }
    local['sync_status'] = SyncStatusContract.synced;
    return local;
  }

  static const _numericos = {'quantidade', 'valor_unitario', 'valor_total'};

  static Object? _escalar(String key, Object? value) {
    if (value == null) return null;
    if (_numericos.contains(key)) {
      if (value is num) return value;
      return num.tryParse(value.toString());
    }
    if (value is String || value is num) return value;
    return value.toString();
  }

  /// Pendência local não é sobrescrita. Remoto mais novo aplica tombstone.
  static bool shouldApplyRemote(
    Map<String, Object?> local,
    Map<String, Object?> pulled,
  ) {
    final status = SyncStatusContract.normalize(
      local['sync_status'] as String?,
    );
    if (status == SyncStatusContract.pendingSync ||
        status == SyncStatusContract.localOnly) {
      return false;
    }
    final localUpdated = DateTime.tryParse('${local['updated_at']}');
    final remoteUpdated = DateTime.tryParse('${pulled['updated_at']}');
    if (localUpdated == null || remoteUpdated == null) return true;
    return !remoteUpdated.isBefore(localUpdated);
  }

  /// `null` mantém a linha local. Nunca apaga no pull.
  static Map<String, Object?>? mergePulled({
    Map<String, Object?>? local,
    required Map<String, Object?> pulled,
  }) {
    if (local == null) {
      return {...pulled, 'sync_status': SyncStatusContract.synced};
    }
    if (!shouldApplyRemote(local, pulled)) return null;
    return {...pulled, 'sync_status': SyncStatusContract.synced};
  }
}
