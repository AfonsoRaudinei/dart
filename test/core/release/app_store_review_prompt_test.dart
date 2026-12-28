import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/release/app_store_review_prompt.dart';

void main() {
  const installedVersion = '1.41.0+386';

  late PreferencesService preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = PreferencesService(await SharedPreferences.getInstance());
  });

  AppStoreReviewPrompt prompt({
    required bool isIos,
    Future<bool> Function()? isAvailable,
    Future<void> Function()? requestReview,
    void Function(Duration duration)? onDelay,
  }) {
    return AppStoreReviewPrompt(
      preferences: preferences,
      installedVersion: installedVersion,
      isIos: isIos,
      isAvailable: isAvailable ?? () async => true,
      requestReview: requestReview ?? () async {},
      delay: (duration) async {
        onDelay?.call(duration);
      },
    );
  }

  test('isIos false não incrementa e não chama requestReview', () async {
    var reviews = 0;
    final store = prompt(
      isIos: false,
      requestReview: () async {
        reviews++;
      },
    );

    await store.noteVisitCompleted();
    await store.noteVisitCompleted();

    expect(reviews, 0);
    expect(preferences.getInt(appStoreReviewCompletedVisitsKey), isNull);
    expect(preferences.getString(appStoreReviewRequestedVersionKey), isNull);
    expect(preferences.getString(appStoreReviewLastAttemptAtKey), isNull);
  });

  test('1 visita no iOS não chama requestReview', () async {
    var reviews = 0;
    var delays = 0;
    final store = prompt(
      isIos: true,
      requestReview: () async {
        reviews++;
      },
      onDelay: (_) => delays++,
    );

    await store.noteVisitCompleted();

    expect(reviews, 0);
    expect(delays, 0);
    expect(preferences.getInt(appStoreReviewCompletedVisitsKey), 1);
    expect(preferences.getString(appStoreReviewRequestedVersionKey), isNull);
    expect(preferences.getString(appStoreReviewLastAttemptAtKey), isNull);
  });

  test(
    '2ª visita chama requestReview e só então grava a versão de marketing',
    () async {
      var reviews = 0;
      String? versionDuringRequest;
      Duration? delayed;
      final store = prompt(
        isIos: true,
        onDelay: (duration) => delayed = duration,
        requestReview: () async {
          reviews++;
          versionDuringRequest = preferences.getString(
            appStoreReviewRequestedVersionKey,
          );
        },
      );

      await store.noteVisitCompleted();
      await store.noteVisitCompleted();

      expect(reviews, 1);
      expect(delayed, const Duration(seconds: 2));
      expect(versionDuringRequest, isNull);
      expect(preferences.getInt(appStoreReviewCompletedVisitsKey), 2);
      expect(
        preferences.getString(appStoreReviewRequestedVersionKey),
        '1.41.0',
      );
      final attempted = preferences.getString(appStoreReviewLastAttemptAtKey);
      expect(attempted, isNotNull);
      expect(DateTime.parse(attempted!).isUtc, isTrue);
    },
  );

  test(
    'se requestReview lança, a versão não é gravada e a visita seguinte tenta de novo',
    () async {
      var reviews = 0;
      final store = prompt(
        isIos: true,
        requestReview: () async {
          reviews++;
          throw StateError('loja');
        },
      );

      await store.noteVisitCompleted();
      await store.noteVisitCompleted();

      expect(reviews, 1);
      expect(preferences.getInt(appStoreReviewCompletedVisitsKey), 2);
      expect(preferences.getString(appStoreReviewRequestedVersionKey), isNull);
      expect(preferences.getString(appStoreReviewLastAttemptAtKey), isNotNull);

      await store.noteVisitCompleted();

      expect(reviews, 2);
      expect(preferences.getInt(appStoreReviewCompletedVisitsKey), 3);
      expect(preferences.getString(appStoreReviewRequestedVersionKey), isNull);
    },
  );

  test(
    'isAvailable false não chama requestReview e não grava a versão',
    () async {
      var reviews = 0;
      var availabilityChecks = 0;
      final store = prompt(
        isIos: true,
        isAvailable: () async {
          availabilityChecks++;
          return false;
        },
        requestReview: () async {
          reviews++;
        },
      );

      await store.noteVisitCompleted();
      await store.noteVisitCompleted();

      expect(availabilityChecks, 1);
      expect(reviews, 0);
      expect(preferences.getInt(appStoreReviewCompletedVisitsKey), 2);
      expect(preferences.getString(appStoreReviewRequestedVersionKey), isNull);
    },
  );

  test(
    'isAvailable false na 2ª visita grava a data da tentativa e não a versão',
    () async {
      final store = prompt(isIos: true, isAvailable: () async => false);

      await store.noteVisitCompleted();
      expect(preferences.getString(appStoreReviewLastAttemptAtKey), isNull);

      await store.noteVisitCompleted();

      final attempted = preferences.getString(appStoreReviewLastAttemptAtKey);
      expect(attempted, isNotNull);
      expect(DateTime.parse(attempted!).isUtc, isTrue);
      expect(preferences.getString(appStoreReviewRequestedVersionKey), isNull);
    },
  );

  test(
    'versão de marketing já gravada incrementa o contador e não pede de novo',
    () async {
      await preferences.setInt(appStoreReviewCompletedVisitsKey, 2);
      await preferences.setString(appStoreReviewRequestedVersionKey, '1.41.0');

      var reviews = 0;
      final store = prompt(
        isIos: true,
        requestReview: () async {
          reviews++;
        },
      );

      await store.noteVisitCompleted();

      expect(reviews, 0);
      expect(preferences.getInt(appStoreReviewCompletedVisitsKey), 3);
      expect(
        preferences.getString(appStoreReviewRequestedVersionKey),
        '1.41.0',
      );
      expect(preferences.getString(appStoreReviewLastAttemptAtKey), isNull);
    },
  );
}
