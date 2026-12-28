import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/session/apple_role_profile_cache.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;

  setUp(() async {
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
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'depois de confirmar Consultor, cache produtor mais novo não vence',
    () async {
      const userId = 'user-apple-cache';
      final cacheUpdatedAt = DateTime.utc(2026, 12, 28, 18, 5);
      final remoteUpdatedAt = DateTime.utc(2026, 12, 28, 18, 0);

      await db.insert('user_profile_cache', {
        'id': userId,
        'email': 'apple@example.test',
        'full_name': 'Conta Apple',
        'role': 'produtor',
        'created_at': '2026-12-28T18:00:00.000Z',
        'updated_at': cacheUpdatedAt.toIso8601String(),
        'sync_status': 0,
      });

      expect(
        localProfileCacheWinsOverRemote(
          cachedUpdatedAt: cacheUpdatedAt,
          remoteUpdatedAt: remoteUpdatedAt,
        ),
        isTrue,
      );

      await invalidateUserProfileCacheForAppleRoleChoice(
        userId: userId,
        database: db,
      );

      final rows = await db.query(
        'user_profile_cache',
        where: 'id = ?',
        whereArgs: [userId],
      );
      expect(rows, isEmpty);
      expect(
        localProfileCacheWinsOverRemote(
          cachedUpdatedAt: null,
          remoteUpdatedAt: remoteUpdatedAt,
        ),
        isFalse,
      );
    },
  );

  test('apaga só a linha do usuário que confirmou o papel', () async {
    await db.insert('user_profile_cache', {
      'id': 'user-keep',
      'email': 'keep@example.test',
      'role': 'produtor',
      'created_at': '2026-12-28T18:00:00.000Z',
      'updated_at': '2026-12-28T18:05:00.000Z',
      'sync_status': 0,
    });
    await db.insert('user_profile_cache', {
      'id': 'user-apple-cache',
      'email': 'apple@example.test',
      'role': 'produtor',
      'created_at': '2026-12-28T18:00:00.000Z',
      'updated_at': '2026-12-28T18:05:00.000Z',
      'sync_status': 0,
    });

    await invalidateUserProfileCacheForAppleRoleChoice(
      userId: 'user-apple-cache',
      database: db,
    );

    final kept = await db.query(
      'user_profile_cache',
      where: 'id = ?',
      whereArgs: ['user-keep'],
    );
    expect(kept, hasLength(1));
    expect(kept.single['role'], 'produtor');
  });
}
