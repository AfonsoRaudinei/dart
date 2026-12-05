import 'package:sqflite/sqflite.dart';

import '../../../core/services/sync_status_contract.dart';

/// O que o produtor informou em um talhão do consultor. ADR-074.
class ProducerFieldPlanting {
  const ProducerFieldPlanting({
    required this.userId,
    required this.fieldId,
    required this.updatedAt,
    this.dataPlantio,
    this.cultivar,
    this.cicloDias,
    this.syncStatus = SyncStatusContract.pendingSync,
  });

  factory ProducerFieldPlanting.fromMap(
    Map<String, Object?> map, {
    String? syncStatus,
  }) {
    return ProducerFieldPlanting(
      userId: map['user_id'].toString(),
      fieldId: map['field_id'].toString(),
      dataPlantio: map['data_plantio'] as String?,
      cultivar: map['cultivar'] as String?,
      cicloDias: (map['ciclo_dias'] as num?)?.toInt(),
      updatedAt: DateTime.parse(map['updated_at'].toString()).toUtc(),
      syncStatus:
          syncStatus ??
          map['sync_status'] as String? ??
          SyncStatusContract.pendingSync,
    );
  }

  final String userId;

  /// Id do desenho do consultor, sem o prefixo da cópia local.
  final String fieldId;
  final String? dataPlantio;
  final String? cultivar;
  final int? cicloDias;
  final DateTime updatedAt;
  final String syncStatus;

  /// Colunas que também existem no Supabase.
  Map<String, Object?> toRemoteMap() => {
    'user_id': userId,
    'field_id': fieldId,
    'data_plantio': dataPlantio,
    'cultivar': cultivar,
    'ciclo_dias': cicloDias,
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}

/// A cópia `vinc_` e o desenho original são o mesmo talhão.
String producerPlantingFieldKey(String drawingId) =>
    drawingId.startsWith('vinc_')
    ? drawingId.substring('vinc_'.length)
    : drawingId;

class ProducerFieldPlantingStore {
  ProducerFieldPlantingStore(this._openDatabase);

  final Future<Database> Function() _openDatabase;
  static const _table = 'producer_field_plantings';

  /// Chave: [ProducerFieldPlanting.fieldId].
  Future<Map<String, ProducerFieldPlanting>> forUser(String userId) async {
    final db = await _openDatabase();
    final rows = await db.query(
      _table,
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    return {
      for (final row in rows)
        row['field_id'] as String: ProducerFieldPlanting.fromMap(row),
    };
  }

  /// Null mantém o valor atual. String vazia limpa.
  Future<void> save({
    required String userId,
    required String fieldId,
    String? dataPlantio,
    String? cultivar,
    String? cicloDias,
  }) async {
    final current = (await forUser(userId))[fieldId];
    String? merge(String? next, String? previous) {
      if (next == null) return previous;
      final trimmed = next.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final ciclo = merge(cicloDias, current?.cicloDias?.toString());
    await _put(
      ProducerFieldPlanting(
        userId: userId,
        fieldId: fieldId,
        dataPlantio: merge(dataPlantio, current?.dataPlantio),
        cultivar: merge(cultivar, current?.cultivar),
        cicloDias: ciclo == null ? null : int.parse(ciclo),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<List<ProducerFieldPlanting>> pending(String userId) async {
    final all = await forUser(userId);
    return all.values
        .where((row) => row.syncStatus == SyncStatusContract.pendingSync)
        .toList(growable: false);
  }

  /// Só marca se a linha não mudou enquanto era enviada.
  Future<void> markSynced(ProducerFieldPlanting sent) async {
    final db = await _openDatabase();
    await db.update(
      _table,
      {'sync_status': SyncStatusContract.synced},
      where: 'user_id = ? AND field_id = ? AND updated_at = ?',
      whereArgs: [
        sent.userId,
        sent.fieldId,
        sent.updatedAt.toUtc().toIso8601String(),
      ],
    );
  }

  /// Vence a gravação mais recente.
  Future<void> upsertRemote(ProducerFieldPlanting remote) async {
    final local = (await forUser(remote.userId))[remote.fieldId];
    if (local != null && local.updatedAt.isAfter(remote.updatedAt)) return;
    await _put(remote);
  }

  Future<void> _put(ProducerFieldPlanting row) async {
    final db = await _openDatabase();
    await db.insert(_table, {
      ...row.toRemoteMap(),
      'sync_status': row.syncStatus,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
