import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/domain/soy_manejo_schedule.dart';
import '../../../core/services/sync_status_contract.dart';
import '../../../core/session/local_session_identity.dart';

class FarmSoyManejoParamsRow {
  FarmSoyManejoParamsRow({
    required this.id,
    required this.farmId,
    required this.userId,
    required this.params,
    required this.updatedAt,
    required this.syncStatus,
  });

  final String id;
  final String farmId;
  final String userId;
  final SoyManejoParams params;
  final DateTime updatedAt;
  final String syncStatus;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'farm_id': farmId,
      'user_id': userId,
      'emergencia_dias': params.emergenciaDias,
      'pos_emergente_dias': params.posEmergenteDias,
      'fung_primeiro_dias': params.fungPrimeiroDias,
      'fung_intervalo_dias': params.fungIntervaloDias,
      'colheita_antecipacao_dias': params.colheitaAntecipacaoDias,
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'sync_status': syncStatus,
    };
  }

  factory FarmSoyManejoParamsRow.fromMap(Map<String, Object?> map) {
    return FarmSoyManejoParamsRow(
      id: map['id'] as String,
      farmId: map['farm_id'] as String,
      userId: map['user_id'] as String? ?? '',
      params: SoyManejoParams(
        emergenciaDias: map['emergencia_dias'] as int? ?? 5,
        posEmergenteDias: map['pos_emergente_dias'] as int? ?? 25,
        fungPrimeiroDias: map['fung_primeiro_dias'] as int? ?? 5,
        fungIntervaloDias: map['fung_intervalo_dias'] as int? ?? 15,
        colheitaAntecipacaoDias:
            map['colheita_antecipacao_dias'] as int? ?? 5,
      ),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      syncStatus:
          map['sync_status'] as String? ?? SyncStatusContract.pendingSync,
    );
  }
}

class FarmSoyManejoParamsStore {
  FarmSoyManejoParamsStore({DatabaseHelper? databaseHelper})
    : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _databaseHelper;
  static const _table = 'farm_soy_manejo_params';

  Future<SoyManejoParams> paramsForFarm({
    required String userId,
    required String farmId,
  }) async {
    final row = await findForFarm(userId: userId, farmId: farmId);
    return row?.params ?? SoyManejoParams.defaults;
  }

  Future<FarmSoyManejoParamsRow?> findForFarm({
    required String userId,
    required String farmId,
  }) async {
    if (userId.isEmpty || farmId.isEmpty) return null;
    final db = await _databaseHelper.database;
    final rows = await db.query(
      _table,
      where: 'user_id = ? AND farm_id = ?',
      whereArgs: [userId, farmId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return FarmSoyManejoParamsRow.fromMap(rows.first);
  }

  Future<void> saveParams({
    required String userId,
    required String farmId,
    required SoyManejoParams params,
  }) async {
    if (userId.isEmpty || farmId.isEmpty) return;
    final db = await _databaseHelper.database;
    final existing = await findForFarm(userId: userId, farmId: farmId);
    final row = FarmSoyManejoParamsRow(
      id: existing?.id ?? const Uuid().v4(),
      farmId: farmId,
      userId: userId,
      params: params,
      updatedAt: DateTime.now().toUtc(),
      syncStatus: SyncStatusContract.pendingSync,
    );
    await db.insert(
      _table,
      row.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<FarmSoyManejoParamsRow>> pending() async {
    final userId = LocalSessionIdentity.resolveUserId().trim();
    if (userId.isEmpty) return const [];
    final db = await _databaseHelper.database;
    final rows = await db.query(
      _table,
      where: 'sync_status = ? AND user_id = ?',
      whereArgs: [SyncStatusContract.pendingSync, userId],
    );
    return rows.map(FarmSoyManejoParamsRow.fromMap).toList();
  }

  Future<void> markSynced(String id) async {
    final db = await _databaseHelper.database;
    await db.update(
      _table,
      {'sync_status': SyncStatusContract.synced},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> upsertRemote(FarmSoyManejoParamsRow remote) async {
    final db = await _databaseHelper.database;
    final local = await findForFarm(
      userId: remote.userId,
      farmId: remote.farmId,
    );
    if (local != null && local.updatedAt.isAfter(remote.updatedAt)) return;
    if (local != null && local.id != remote.id) {
      await db.delete(_table, where: 'id = ?', whereArgs: [local.id]);
    }
    await db.insert(
      _table,
      remote.copyWithSync(SyncStatusContract.synced).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}

extension on FarmSoyManejoParamsRow {
  FarmSoyManejoParamsRow copyWithSync(String syncStatus) {
    return FarmSoyManejoParamsRow(
      id: id,
      farmId: farmId,
      userId: userId,
      params: params,
      updatedAt: updatedAt,
      syncStatus: syncStatus,
    );
  }
}