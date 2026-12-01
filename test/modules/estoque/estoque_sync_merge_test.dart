import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/services/sync_status_contract.dart';
import 'package:soloforte_app/modules/estoque/data/estoque_sync_service.dart';

void main() {
  test('pendência local não é sobrescrita pelo pull', () {
    final local = {
      'id': '1',
      'sync_status': SyncStatusContract.pendingSync,
      'updated_at': '2026-11-01T00:00:00.000Z',
      'nome': 'local',
    };
    final pulled = {
      'id': '1',
      'updated_at': '2026-11-30T00:00:00.000Z',
      'nome': 'remoto',
      'deleted_at': '2026-11-30T00:00:00.000Z',
    };

    expect(EstoqueSyncService.shouldApplyRemote(local, pulled), isFalse);
    expect(
      EstoqueSyncService.mergePulled(local: local, pulled: pulled),
      isNull,
    );
  });

  test('remoto mais novo aplica tombstone sem apagar a decisão de merge', () {
    final local = {
      'id': '1',
      'sync_status': SyncStatusContract.synced,
      'updated_at': '2026-11-01T00:00:00.000Z',
    };
    final pulled = {
      'id': '1',
      'updated_at': '2026-11-30T00:00:00.000Z',
      'deleted_at': '2026-11-30T00:00:00.000Z',
    };

    final merged = EstoqueSyncService.mergePulled(local: local, pulled: pulled);

    expect(merged, isNotNull);
    expect(merged!['deleted_at'], '2026-11-30T00:00:00.000Z');
    expect(merged['sync_status'], SyncStatusContract.synced);
  });

  test('linha ausente no aparelho entra como sincronizada', () {
    final merged = EstoqueSyncService.mergePulled(
      pulled: {
        'id': '2',
        'nome': 'Glifosato',
        'sync_status': SyncStatusContract.pendingSync,
      },
    );

    expect(merged!['nome'], 'Glifosato');
    expect(merged['sync_status'], SyncStatusContract.synced);
  });
}
