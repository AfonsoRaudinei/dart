import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/pending_apple_role_store.dart';

void main() {
  setUp(PendingAppleRoleStore.resetMemoryForTest);

  test('marca pendente em memória na hora, por user id', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = PendingAppleRoleStore(PreferencesService(prefs));

    final persist = store.markPending('user-1');

    expect(store.isPending('user-1'), isTrue);
    expect(store.isPending('user-2'), isFalse);
    await persist;
  });

  test('restaura do disco depois de perder a memória', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = PendingAppleRoleStore(PreferencesService(prefs));

    await store.markPending('user-1');
    PendingAppleRoleStore.resetMemoryForTest();

    expect(
      PendingAppleRoleStore(PreferencesService(prefs)).isPending('user-1'),
      isTrue,
    );
  });

  test('clear remove o flag e não expira sozinho', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = PendingAppleRoleStore(PreferencesService(prefs));

    await store.markPending('user-1');
    expect(store.isPending('user-1'), isTrue);

    await store.clear('user-1');
    expect(store.isPending('user-1'), isFalse);
  });
}
