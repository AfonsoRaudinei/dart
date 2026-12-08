import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/release/app_store_review.dart';

void main() {
  group('shouldRequestAppStoreReview', () {
    test('menos de duas visitas não pede', () {
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 0,
          installedVersion: '1.41.0+386',
          requestedVersion: null,
        ),
        isFalse,
      );
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 1,
          installedVersion: '1.41.0',
          requestedVersion: null,
        ),
        isFalse,
      );
    });

    test('duas visitas e versão ainda não pedida pede', () {
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 2,
          installedVersion: '1.41.0+386',
          requestedVersion: null,
        ),
        isTrue,
      );
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 3,
          installedVersion: '1.41.0+386',
          requestedVersion: '',
        ),
        isTrue,
      );
    });

    test('a mesma versão de marketing não pede de novo', () {
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 2,
          installedVersion: '1.41.0+386',
          requestedVersion: '1.41.0',
        ),
        isFalse,
      );
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 4,
          installedVersion: '1.41.0+390',
          requestedVersion: '1.41.0+386',
        ),
        isFalse,
      );
    });

    test('versão de marketing nova pede outra vez', () {
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 2,
          installedVersion: '1.42.0+1',
          requestedVersion: '1.41.0+386',
        ),
        isTrue,
      );
    });

    test('versão instalada vazia não pede', () {
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 2,
          installedVersion: '  +386',
          requestedVersion: null,
        ),
        isFalse,
      );
    });
  });
}
