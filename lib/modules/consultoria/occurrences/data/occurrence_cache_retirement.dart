import 'package:sqflite/sqflite.dart';
import 'package:soloforte_app/core/services/sync_status_contract.dart';

/// Pull da linha própria: a cópia `_cache_` sai da leitura.
/// A ocorrência sincronizável permanece; só a cópia local é marcada excluída.
Future<void> retireCacheCopiesOfOwnedPull(
  DatabaseExecutor db,
  String remoteId,
) async {
  final normalized = remoteId.trim();
  if (normalized.isEmpty) return;
  final escaped = normalized
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
  final now = DateTime.now().toUtc().toIso8601String();
  await db.update(
    'occurrences',
    {
      'sync_status': SyncStatusContract.deletedLocal,
      'deleted_at': now,
      'updated_at': now,
    },
    where:
        'id != ? AND deleted_at IS NULL AND '
        "(cached_by_user_id IS NOT NULL AND TRIM(cached_by_user_id) != '') AND "
        "(remote_id = ? OR id LIKE ? ESCAPE '\\')",
    whereArgs: [normalized, normalized, '$escaped\\_cache\\_%'],
  );
}
