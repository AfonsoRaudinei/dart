import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/session/local_session_identity.dart';

/// Predicados de isenção ADR-066 §3 — sem importar `marketing/` nem `produtor/`.
class DrawingSyncQuotaExemptions {
  DrawingSyncQuotaExemptions({DatabaseHelper? databaseHelper})
    : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  final DatabaseHelper _databaseHelper;

  Future<bool> isExempt({
    required String drawingId,
    String? clienteId,
  }) async {
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty) return false;
    if (await _exemptByMarketingCase(drawingId: drawingId, userId: userId)) {
      return true;
    }
    if (clienteId != null &&
        clienteId.isNotEmpty &&
        await _exemptByProducerShare(
          consultorUserId: userId,
          clienteId: clienteId,
        )) {
      return true;
    }
    return false;
  }

  Future<bool> _exemptByMarketingCase({
    required String drawingId,
    required String userId,
  }) async {
    try {
      final dbPath = await getDatabasesPath();
      final db = await openDatabase(p.join(dbPath, 'marketing_cases.db'));
      try {
        final rows = await db.query(
          'marketing_cases_cache',
          columns: ['data', 'user_id'],
        );
        for (final row in rows) {
          final raw = row['data'];
          if (raw is! String || raw.isEmpty) continue;
          final map = jsonDecode(raw) as Map<String, dynamic>;
          if ((map['drawing_id'] as String?) != drawingId) continue;
          final caseUserId =
              map['user_id'] as String? ?? map['owner_user_id'] as String?;
          if (caseUserId != null && caseUserId != userId) continue;
          final status = (map['status'] as String?)?.toLowerCase();
          if (status != 'published') continue;
          if (map['deletado_em'] != null) continue;
          return true;
        }
      } finally {
        await db.close();
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  Future<bool> _exemptByProducerShare({
    required String consultorUserId,
    required String clienteId,
  }) async {
    try {
      final db = await _databaseHelper.database;
      final rows = await db.query(
        'producer_client_links',
        columns: ['id'],
        where:
            'consultor_user_id = ? AND client_id = ? AND status = ? '
            'AND share_fields = 1',
        whereArgs: [consultorUserId, clienteId, 'active'],
        limit: 1,
      );
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}