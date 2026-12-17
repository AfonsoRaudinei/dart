import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/services/push_device_registrar.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/shared_pin_push.dart';

void main() {
  test('pede push só de pin novo pendente com cliente', () {
    expect(
      shouldRequestSharedPinPush(
        syncStatus: 'pending_sync',
        deleted: false,
        clientId: 'cliente-1',
      ),
      isTrue,
    );
    expect(
      shouldRequestSharedPinPush(
        syncStatus: 'synced',
        deleted: false,
        clientId: 'cliente-1',
      ),
      isFalse,
    );
    expect(
      shouldRequestSharedPinPush(
        syncStatus: 'pending_sync',
        deleted: true,
        clientId: 'cliente-1',
      ),
      isFalse,
    );
    expect(
      shouldRequestSharedPinPush(
        syncStatus: 'deleted_local',
        deleted: false,
        clientId: 'cliente-1',
      ),
      isFalse,
    );
    expect(
      shouldRequestSharedPinPush(
        syncStatus: 'pending_sync',
        deleted: false,
        clientId: '  ',
      ),
      isFalse,
    );
  });

  test('o mesmo token em outra conta grava de novo', () {
    expect(
      shouldUpsertPushToken(
        userId: 'conta-b',
        token: 'abc',
        lastUserId: 'conta-a',
        lastToken: 'abc',
      ),
      isTrue,
    );
    expect(
      shouldUpsertPushToken(
        userId: 'conta-a',
        token: 'abc',
        lastUserId: 'conta-a',
        lastToken: 'abc',
      ),
      isFalse,
    );
  });
}
