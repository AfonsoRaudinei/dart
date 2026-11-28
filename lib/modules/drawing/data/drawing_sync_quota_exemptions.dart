import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/session/local_session_identity.dart';

/// Predicados de isenção ADR-066 §3 — sem importar `marketing/` nem `produtor/`.
class DrawingSyncQuotaExemptions {
  const DrawingSyncQuotaExemptions({
    Set<String>? publishedDrawingIds,
    Set<String>? producerSharedClientIds,
  }) : _publishedDrawingIds = publishedDrawingIds ?? const {},
       _producerSharedClientIds = producerSharedClientIds ?? const {};

  final Set<String> _publishedDrawingIds;
  final Set<String> _producerSharedClientIds;

  static Future<DrawingSyncQuotaExemptions> loadForCurrentUser({
    SupabaseClient? supabase,
  }) async {
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty) {
      return const DrawingSyncQuotaExemptions();
    }
    final published = await _loadPublishedDrawingIds(userId);
    final sharedClients = await _loadProducerSharedClientIds(
      supabase ?? Supabase.instance.client,
      userId,
    );
    return DrawingSyncQuotaExemptions(
      publishedDrawingIds: published,
      producerSharedClientIds: sharedClients,
    );
  }

  static Future<Set<String>> _loadPublishedDrawingIds(String userId) async {
    final ids = <String>{};
    try {
      final dbPath = await getDatabasesPath();
      final db = await openDatabase(p.join(dbPath, 'marketing_cases.db'));
      final rows = await db.query(
        'marketing_cases_cache',
        columns: ['data', 'user_id'],
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      for (final row in rows) {
        final raw = row['data'];
        if (raw is! String || raw.isEmpty) continue;
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final drawingId = map['drawing_id'] as String?;
        if (drawingId == null || drawingId.isEmpty) continue;
        final caseUserId =
            row['user_id'] as String? ??
            map['user_id'] as String? ??
            map['owner_user_id'] as String?;
        if (caseUserId != null && caseUserId != userId) continue;
        final status = (map['status'] as String?)?.toLowerCase();
        if (status != 'published') continue;
        if (map['deletado_em'] != null) continue;
        ids.add(drawingId);
      }
    } catch (_) {
      return ids;
    }
    return ids;
  }

  static Future<Set<String>> _loadProducerSharedClientIds(
    SupabaseClient client,
    String consultorUserId,
  ) async {
    if (client.auth.currentUser?.id != consultorUserId) return {};
    try {
      final rows = await client
          .from('producer_client_links')
          .select('client_id')
          .eq('consultor_user_id', consultorUserId)
          .eq('status', 'active')
          .eq('share_fields', true);
      return {
        for (final row in rows as List)
          if ((row['client_id'] as String?)?.isNotEmpty ?? false)
            row['client_id'] as String,
      };
    } catch (_) {
      return {};
    }
  }

  Future<bool> isExempt({
    required String drawingId,
    String? clienteId,
  }) async {
    if (_publishedDrawingIds.contains(drawingId)) return true;
    if (clienteId != null &&
        clienteId.isNotEmpty &&
        _producerSharedClientIds.contains(clienteId)) {
      return true;
    }
    return false;
  }
}