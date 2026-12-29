import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/apple_role_choice_confirm.dart';
import 'package:soloforte_app/core/session/apple_role_profile_cache.dart';
import 'package:soloforte_app/core/session/pending_apple_role_store.dart';
import 'package:soloforte_app/core/session/profile_role_resolver.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const userId = 'user-apple-confirm';
  const displayName = 'Conta Apple';
  const updatedAt = '2026-12-28T18:10:00.000Z';

  late Database db;
  late PendingAppleRoleStore pendingStore;
  late _ConfirmRecorder recorder;

  setUp(() async {
    PendingAppleRoleStore.resetMemoryForTest();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    pendingStore = PendingAppleRoleStore(PreferencesService(prefs));
    await pendingStore.markPending(userId);

    databaseFactory = databaseFactoryFfi;
    db = await openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE user_profile_cache (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL,
        full_name TEXT,
        phone TEXT,
        role TEXT,
        photo_url TEXT,
        crea_number TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status INTEGER NOT NULL DEFAULT 0
      )
    ''');

    recorder = _ConfirmRecorder(
      db: db,
      pendingStore: pendingStore,
      updateRows: 1,
    );
  });

  tearDown(() async {
    await db.close();
    PendingAppleRoleStore.resetMemoryForTest();
  });

  Future<void> confirm(String role) {
    return confirmAppleRoleChoiceSequence(
      role: role,
      userId: userId,
      displayName: displayName,
      updatedAt: updatedAt,
      updateProfileRole: recorder.updateProfileRole,
      upsertProfile: recorder.upsertProfile,
      updateUserMetadataRole: recorder.updateUserMetadataRole,
      invalidateProfileCache: recorder.invalidateProfileCache,
      clearPendingAppleRole: recorder.clearPendingAppleRole,
    );
  }

  test('recusa papel desconhecido sem gravar nada', () async {
    await expectLater(
      confirm('admin'),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('Escolha Produtor ou Consultor para continuar.'),
        ),
      ),
    );

    expect(recorder.calls, isEmpty);
    expect(pendingStore.isPending(userId), isTrue);
  });

  test(
    'confirma Consultor na ordem: perfis, metadata, cache, pendente',
    () async {
      await confirm('consultor');

      expect(recorder.calls, [
        'updateProfileRole:consultor',
        'updateUserMetadataRole:consultor:role_confirmed=true',
        'invalidateProfileCache:$userId',
        'clearPendingAppleRole:$userId',
      ]);
      expect(recorder.upserts, isEmpty);
      expect(recorder.metadataWrites, [
        {'role': 'consultor', 'roleConfirmed': true},
      ]);
      expect(pendingStore.isPending(userId), isFalse);
    },
  );

  test('faz upsert de perfis quando o update não acha a linha', () async {
    recorder.updateRows = 0;

    await confirm('consultor');

    expect(recorder.calls, [
      'updateProfileRole:consultor',
      'upsertProfile:consultor',
      'updateUserMetadataRole:consultor:role_confirmed=true',
      'invalidateProfileCache:$userId',
      'clearPendingAppleRole:$userId',
    ]);
    expect(recorder.upserts, [
      {
        'userId': userId,
        'name': displayName,
        'role': 'consultor',
        'updatedAt': updatedAt,
      },
    ]);
  });

  test(
    'se o cache falhar, o pendente fica e o erro pede para tentar de novo',
    () async {
      recorder.failCacheDelete = true;

      await expectLater(
        confirm('consultor'),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains(kAppleRoleChoiceSaveError),
          ),
        ),
      );

      expect(recorder.calls, [
        'updateProfileRole:consultor',
        'updateUserMetadataRole:consultor:role_confirmed=true',
        'invalidateProfileCache:$userId',
      ]);
      expect(pendingStore.isPending(userId), isTrue);
    },
  );

  test(
    'se o metadata falhar, o pendente permanece e o cache não é limpo',
    () async {
      recorder.failMetadataUpdate = true;

      await expectLater(confirm('consultor'), throwsA(isA<StateError>()));

      expect(recorder.calls, [
        'updateProfileRole:consultor',
        'updateUserMetadataRole:consultor:role_confirmed=true',
      ]);
      expect(pendingStore.isPending(userId), isTrue);
    },
  );

  test(
    'depois de confirmar Consultor, cache produtor some e a próxima leitura vê consultor',
    () async {
      final cacheUpdatedAt = DateTime.utc(2026, 12, 28, 18, 5);
      final remoteUpdatedAt = DateTime.utc(2026, 12, 28, 18, 0);

      await db.insert('user_profile_cache', {
        'id': userId,
        'email': 'apple@example.test',
        'full_name': displayName,
        'role': 'produtor',
        'created_at': '2026-12-28T18:00:00.000Z',
        'updated_at': cacheUpdatedAt.toIso8601String(),
        'sync_status': 0,
      });

      expect(
        _simulateNextProfileRead(
          cacheRows: await db.query(
            'user_profile_cache',
            where: 'id = ?',
            whereArgs: [userId],
          ),
          remoteRole: 'produtor',
          remoteUpdatedAt: remoteUpdatedAt,
          metadataRole: null,
        ),
        'produtor',
      );

      await confirm('consultor');

      final cacheRows = await db.query(
        'user_profile_cache',
        where: 'id = ?',
        whereArgs: [userId],
      );
      expect(cacheRows, isEmpty);
      expect(
        _simulateNextProfileRead(
          cacheRows: cacheRows,
          remoteRole: 'consultor',
          remoteUpdatedAt: remoteUpdatedAt,
          metadataRole: 'consultor',
        ),
        'consultor',
      );
    },
  );
}

/// Espelha a decisão de `getCurrentProfile`: cache mais novo vence; senão o remoto.
String _simulateNextProfileRead({
  required List<Map<String, Object?>> cacheRows,
  required String remoteRole,
  required DateTime remoteUpdatedAt,
  required String? metadataRole,
}) {
  if (cacheRows.isNotEmpty) {
    final cached = cacheRows.single;
    final cachedUpdatedAt = DateTime.tryParse(
      (cached['updated_at'] as String?) ?? '',
    );
    if (localProfileCacheWinsOverRemote(
      cachedUpdatedAt: cachedUpdatedAt,
      remoteUpdatedAt: remoteUpdatedAt,
    )) {
      return ProfileRoleResolver.resolve(
        metadataRole: metadataRole,
        profileRole: cached['role'] as String?,
      );
    }
  }
  return ProfileRoleResolver.resolve(
    metadataRole: metadataRole,
    profileRole: remoteRole,
  );
}

class _ConfirmRecorder {
  _ConfirmRecorder({
    required this.db,
    required this.pendingStore,
    required this.updateRows,
  });

  final Database db;
  final PendingAppleRoleStore pendingStore;
  int updateRows;
  bool failCacheDelete = false;
  bool failMetadataUpdate = false;
  final List<String> calls = <String>[];
  final List<Map<String, String>> upserts = <Map<String, String>>[];
  final List<Map<String, Object>> metadataWrites = <Map<String, Object>>[];

  Future<int> updateProfileRole({
    required String userId,
    required String role,
    required String updatedAt,
  }) async {
    calls.add('updateProfileRole:$role');
    return updateRows;
  }

  Future<void> upsertProfile({
    required String userId,
    required String name,
    required String role,
    required String updatedAt,
  }) async {
    calls.add('upsertProfile:$role');
    upserts.add({
      'userId': userId,
      'name': name,
      'role': role,
      'updatedAt': updatedAt,
    });
  }

  Future<void> updateUserMetadataRole({
    required String role,
    required bool roleConfirmed,
  }) async {
    calls.add('updateUserMetadataRole:$role:role_confirmed=$roleConfirmed');
    metadataWrites.add({'role': role, 'roleConfirmed': roleConfirmed});
    if (failMetadataUpdate) {
      throw StateError('metadata update failed');
    }
  }

  Future<void> invalidateProfileCache(String userId) async {
    calls.add('invalidateProfileCache:$userId');
    if (failCacheDelete) {
      throw StateError('cache delete failed');
    }
    await invalidateUserProfileCacheForAppleRoleChoice(
      userId: userId,
      database: db,
    );
  }

  Future<void> clearPendingAppleRole(String userId) async {
    calls.add('clearPendingAppleRole:$userId');
    await pendingStore.clear(userId);
  }
}
