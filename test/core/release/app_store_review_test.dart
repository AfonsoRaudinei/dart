import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/release/app_store_review.dart';

void main() {
  group('shouldRequestAppStoreReview', () {
<<<<<<< HEAD
    test('menos de duas visitas não pede', () {
=======
    test('0 e 1 visita não pedem', () {
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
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
<<<<<<< HEAD
          installedVersion: '1.41.0',
=======
          installedVersion: '1.41.0+386',
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
          requestedVersion: null,
        ),
        isFalse,
      );
    });

<<<<<<< HEAD
    test('duas visitas e versão ainda não pedida pede', () {
=======
    test('2 visitas com requested null pede; 3 com string vazia pede', () {
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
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

<<<<<<< HEAD
    test('a mesma versão de marketing não pede de novo', () {
=======
    test('mesma versão de marketing não pede de novo', () {
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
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
<<<<<<< HEAD
          installedVersion: '1.41.0+391',
=======
          installedVersion: '1.41.0+390',
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
          requestedVersion: '1.41.0+386',
        ),
        isFalse,
      );
    });

<<<<<<< HEAD
    test('versão de marketing nova pede outra vez', () {
=======
    test('versão nova 1.42.0 pede de novo', () {
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
      expect(
        shouldRequestAppStoreReview(
          completedVisits: 2,
          installedVersion: '1.42.0+1',
          requestedVersion: '1.41.0+386',
        ),
        isTrue,
      );
    });

<<<<<<< HEAD
    test('versão instalada vazia não pede', () {
=======
    test('instalada sem versão de marketing não pede', () {
>>>>>>> 41658ebb (test(core): política de pedido de avaliação na App Store)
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
