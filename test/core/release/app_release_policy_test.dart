import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/release/app_release_policy.dart';

void main() {
  group('resolveAppRelease', () {
    test('1.38.0 contra latest 1.39.0 e min 1.38.0 é aviso', () {
      expect(
        resolveAppRelease(
          installed: '1.38.0',
          remoteAvailable: true,
          remoteMin: '1.38.0',
          remoteLatest: '1.39.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: null,
        ),
        AppReleaseLevel.soft,
      );
    });

    test('1.38.0 contra min 1.39.0 é bloqueio', () {
      expect(
        resolveAppRelease(
          installed: '1.38.0',
          remoteAvailable: true,
          remoteMin: '1.39.0',
          remoteLatest: '1.40.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: null,
        ),
        AppReleaseLevel.hard,
      );
    });

    test('1.39.0+371 contra 1.39.0 ignora o build', () {
      expect(
        resolveAppRelease(
          installed: '1.39.0+371',
          remoteAvailable: true,
          remoteMin: '1.39.0',
          remoteLatest: '1.39.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: null,
        ),
        AppReleaseLevel.none,
      );
    });

    test('1.40.0 contra latest 1.39.0 segue', () {
      expect(
        resolveAppRelease(
          installed: '1.40.0',
          remoteAvailable: true,
          remoteMin: '1.39.0',
          remoteLatest: '1.39.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: null,
        ),
        AppReleaseLevel.none,
      );
    });

    test('versão ilegível segue', () {
      expect(
        resolveAppRelease(
          installed: 'abc',
          remoteAvailable: true,
          remoteMin: '1.0.0',
          remoteLatest: '2.0.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: null,
        ),
        AppReleaseLevel.none,
      );
      expect(
        resolveAppRelease(
          installed: '1.39.0',
          remoteAvailable: true,
          remoteMin: '1.0.0',
          remoteLatest: 'nova',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: null,
        ),
        AppReleaseLevel.none,
      );
    });

    test('cache offline bloqueia só quando o mínimo está acima', () {
      expect(
        resolveAppRelease(
          installed: '1.38.0',
          remoteAvailable: false,
          remoteMin: null,
          remoteLatest: null,
          cachedMin: '1.39.0',
          cachedLatest: '1.40.0',
          dismissedLatest: null,
        ),
        AppReleaseLevel.hard,
      );
      expect(
        resolveAppRelease(
          installed: '1.38.0',
          remoteAvailable: false,
          remoteMin: null,
          remoteLatest: null,
          cachedMin: '1.38.0',
          cachedLatest: '1.39.0',
          dismissedLatest: null,
        ),
        AppReleaseLevel.none,
      );
    });

    test('dispensa da latest atual esconde o aviso e latest nova mostra', () {
      expect(
        resolveAppRelease(
          installed: '1.38.0',
          remoteAvailable: true,
          remoteMin: '1.38.0',
          remoteLatest: '1.39.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: '1.39.0',
        ),
        AppReleaseLevel.none,
      );
      expect(
        resolveAppRelease(
          installed: '1.38.0',
          remoteAvailable: true,
          remoteMin: '1.38.0',
          remoteLatest: '1.40.0',
          cachedMin: null,
          cachedLatest: null,
          dismissedLatest: '1.39.0',
        ),
        AppReleaseLevel.soft,
      );
    });
  });
}
