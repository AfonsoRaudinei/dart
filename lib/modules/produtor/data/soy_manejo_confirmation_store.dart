import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/domain/soy_manejo_confirmation.dart';
import '../../../core/services/sync_status_contract.dart';

const _table = 'soy_manejo_confirmations';

/// SQLite das confirmações. Só acrescenta; não apaga nem reescreve resposta.
class SoyManejoConfirmationStore {
  SoyManejoConfirmationStore(this._openDatabase);

  /// Banco do aparelho.
  SoyManejoConfirmationStore.local()
    : this(() => DatabaseHelper.instance.database);

  final Future<Database> Function() _openDatabase;

  Future<List<SoyManejoConfirmation>> listFor(String userId) async {
    final db = await _openDatabase();
    final rows = await db.query(
      _table,
      where: 'local_user_id = ?',
      whereArgs: [userId],
    );
    return rows.map(soyManejoConfirmationFromRow).toList(growable: false);
  }

  Future<List<SoyManejoConfirmation>> pending(String userId) async {
    final db = await _openDatabase();
    final rows = await db.query(
      _table,
      where: 'local_user_id = ? AND answered_by = ? AND sync_status != ?',
      whereArgs: [userId, userId, SyncStatusContract.synced],
      orderBy: 'answered_at',
    );
    return rows.map(soyManejoConfirmationFromRow).toList(growable: false);
  }

  Future<void> insertLocal(String userId, SoyManejoConfirmation record) async {
    final db = await _openDatabase();
    await db.insert(
      _table,
      _row(userId, record, SyncStatusContract.pendingSync),
    );
  }

  /// A linha do servidor traz o nome e o papel de quem respondeu.
  Future<void> upsertRemote(String userId, SoyManejoConfirmation record) async {
    final db = await _openDatabase();
    await db.insert(
      _table,
      _row(userId, record, SyncStatusContract.synced),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> markStatus(String userId, String id, String syncStatus) async {
    final db = await _openDatabase();
    await db.update(
      _table,
      {'sync_status': syncStatus},
      where: 'id = ? AND local_user_id = ?',
      whereArgs: [id, userId],
    );
  }

  Map<String, Object?> _row(
    String userId,
    SoyManejoConfirmation record,
    String syncStatus,
  ) {
    return {
      'id': record.id,
      'local_user_id': userId,
      'drawing_id': record.fieldId,
      'cycle_key': record.cycleKey,
      'stage': record.stage,
      'done': record.done ? 1 : 0,
      'done_date': record.doneDate,
      'reason': record.reason,
      'answered_by': record.answeredBy,
      'answered_by_name': record.answeredByName,
      'answered_by_role': record.answeredByRole,
      'answered_at': record.answeredAt.toUtc().toIso8601String(),
      'sync_status': syncStatus,
    };
  }
}

/// Serve para a linha do SQLite (`done` 0/1) e para a do servidor (boolean).
SoyManejoConfirmation soyManejoConfirmationFromRow(Map<String, Object?> row) {
  final done = row['done'];
  return SoyManejoConfirmation(
    id: row['id'].toString(),
    fieldId: row['drawing_id'].toString(),
    cycleKey: row['cycle_key'].toString(),
    stage: row['stage'].toString(),
    done: done == true || done == 1,
    doneDate: row['done_date']?.toString(),
    reason: row['reason']?.toString(),
    answeredBy: row['answered_by'].toString(),
    answeredByName: row['answered_by_name']?.toString() ?? '',
    answeredByRole: row['answered_by_role']?.toString() ?? '',
    answeredAt: DateTime.parse(row['answered_at'].toString()).toUtc(),
  );
}
