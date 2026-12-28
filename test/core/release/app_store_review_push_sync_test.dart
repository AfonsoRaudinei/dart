import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/release/app_store_review_prompt.dart';
import 'package:soloforte_app/core/release/app_store_review_push_sync.dart';

void main() {
  late PreferencesService preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = PreferencesService(await SharedPreferences.getInstance());
  });

  test('reviewPromptUpsertRow nunca envia last_push_sent_at', () {
    final row = reviewPromptUpsertRow(
      userId: 'user-1',
      completedVisits: 2,
      lastNativeAttemptAt: '2026-09-01T12:00:00.000Z',
      storeListingOpenedAt: '2026-09-02T12:00:00.000Z',
      updatedAt: DateTime.utc(2026, 12, 28, 12),
    );

    expect(row.containsKey('last_push_sent_at'), isFalse);
    expect(row['user_id'], 'user-1');
    expect(row['completed_visits'], 2);
    expect(row['last_native_attempt_at'], '2026-09-01T12:00:00.000Z');
    expect(row['store_listing_opened_at'], '2026-09-02T12:00:00.000Z');
  });

  test('fora do iOS o sync não grava', () async {
    var upserts = 0;
    await syncAppStoreReviewPrompt(
      preferences: preferences,
      isIos: false,
      userId: 'user-1',
      upsert: (_) async {
        upserts++;
      },
    );
    expect(upserts, 0);
  });

  test('sem usuário o sync não grava', () async {
    var upserts = 0;
    await syncAppStoreReviewPrompt(
      preferences: preferences,
      isIos: true,
      userId: '',
      upsert: (_) async {
        upserts++;
      },
    );
    expect(upserts, 0);
  });

  test(
    'versão de marketing já pedida sem tentativa local faz backfill de agora',
    () async {
      await preferences.setInt(appStoreReviewCompletedVisitsKey, 2);
      await preferences.setString(appStoreReviewRequestedVersionKey, '1.41.0');

      Map<String, Object?>? sent;
      await syncAppStoreReviewPrompt(
        preferences: preferences,
        isIos: true,
        userId: 'user-1',
        upsert: (row) async {
          sent = row;
        },
      );

      final backfill = preferences.getString(appStoreReviewLastAttemptAtKey);
      expect(backfill, isNotNull);
      expect(DateTime.parse(backfill!).isUtc, isTrue);
      expect(sent, isNotNull);
      expect(sent!['completed_visits'], 2);
      expect(sent!['last_native_attempt_at'], backfill);
      expect(sent!.containsKey('last_push_sent_at'), isFalse);
    },
  );

  test('falha de rede no sync não lança para a UI', () async {
    await preferences.setInt(appStoreReviewCompletedVisitsKey, 2);
    await preferences.setString(
      appStoreReviewLastAttemptAtKey,
      '2026-09-01T12:00:00.000Z',
    );

    await syncAppStoreReviewPrompt(
      preferences: preferences,
      isIos: true,
      userId: 'user-1',
      upsert: (_) async {
        throw StateError('rede');
      },
    );
  });

  test(
    'markStoreListingOpened grava a abertura sem last_push_sent_at',
    () async {
      await preferences.setInt(appStoreReviewCompletedVisitsKey, 3);
      Map<String, Object?>? sent;
      await markStoreListingOpened(
        preferences: preferences,
        isIos: true,
        userId: 'user-1',
        upsert: (row) async {
          sent = row;
        },
      );

      expect(sent, isNotNull);
      expect(sent!['user_id'], 'user-1');
      expect(sent!['completed_visits'], 3);
      expect(sent!['store_listing_opened_at'], isNotNull);
      expect(sent!.containsKey('last_push_sent_at'), isFalse);
    },
  );
}
