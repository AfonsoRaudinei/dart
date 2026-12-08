import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/data/shared_pin_notice.dart';

void main() {
  const other = SharedPinArrival(
    remoteId: 'pin-1',
    lat: -23.55052,
    lng: -46.633308,
    isNewLocal: true,
  );

  group('resolveSharedPinNotice', () {
    test('primeira vez não anuncia e devolve os ids atuais', () {
      final plan = resolveSharedPinNotice(
        baselineReady: false,
        announcedIds: const [],
        arrivals: const [
          other,
          SharedPinArrival(
            remoteId: 'own',
            ownedByCurrentUser: true,
            isNewLocal: true,
            lat: -10,
            lng: -40,
          ),
          SharedPinArrival(remoteId: 'gone', deleted: true, isNewLocal: true),
          SharedPinArrival(remoteId: 'pin-2', isNewLocal: true),
        ],
      );

      expect(plan.message, isNull);
      expect(plan.payload, isNull);
      expect(plan.idsToStore, ['pin-1', 'pin-2']);
    });

    test('um pin novo de outra conta anuncia no singular', () {
      final plan = resolveSharedPinNotice(
        baselineReady: true,
        announcedIds: const ['old'],
        arrivals: const [other],
      );

      expect(plan.message, sharedPinNoticeOne);
      expect(plan.idsToStore, ['pin-1']);
      expect(plan.payload, '/map?modo=foco&lat=-23.550520&lng=-46.633308');
    });

    test('vários pins viram um aviso no plural', () {
      final plan = resolveSharedPinNotice(
        baselineReady: true,
        announcedIds: const [],
        arrivals: const [
          other,
          SharedPinArrival(
            remoteId: 'pin-2',
            lat: -15.1,
            lng: -47.2,
            isNewLocal: true,
          ),
        ],
      );

      expect(plan.message, sharedPinNoticeMany);
      expect(plan.idsToStore, ['pin-1', 'pin-2']);
      expect(plan.payload, contains('lat=-23.550520'));
    });

    test(
      'não anuncia a própria, a apagada, a já vista nem a que já estava',
      () {
        final plan = resolveSharedPinNotice(
          baselineReady: true,
          announcedIds: const ['seen'],
          arrivals: const [
            SharedPinArrival(
              remoteId: 'own',
              ownedByCurrentUser: true,
              isNewLocal: true,
              lat: -10,
              lng: -40,
            ),
            SharedPinArrival(
              remoteId: 'gone',
              deleted: true,
              isNewLocal: true,
              lat: -10,
              lng: -41,
            ),
            SharedPinArrival(
              remoteId: 'seen',
              isNewLocal: true,
              lat: -10,
              lng: -42,
            ),
            SharedPinArrival(
              remoteId: 'already-local',
              isNewLocal: false,
              lat: -10,
              lng: -43,
            ),
            SharedPinArrival(remoteId: '  ', isNewLocal: true),
          ],
        );

        expect(plan.message, isNull);
        expect(plan.idsToStore, isEmpty);
      },
    );

    test('sem coordenada válida o texto sai e o payload fica nulo', () {
      final plan = resolveSharedPinNotice(
        baselineReady: true,
        announcedIds: const [],
        arrivals: const [
          SharedPinArrival(remoteId: 'zero', lat: 0, lng: 0, isNewLocal: true),
          SharedPinArrival(
            remoteId: 'nan',
            lat: double.nan,
            lng: -46,
            isNewLocal: true,
          ),
          SharedPinArrival(
            remoteId: 'out',
            lat: 120,
            lng: -46,
            isNewLocal: true,
          ),
          SharedPinArrival(remoteId: 'missing', isNewLocal: true),
        ],
      );

      expect(plan.message, sharedPinNoticeMany);
      expect(plan.payload, isNull);
    });

    test('usa a primeira coordenada válida', () {
      final plan = resolveSharedPinNotice(
        baselineReady: true,
        announcedIds: const [],
        arrivals: const [
          SharedPinArrival(remoteId: 'bad', lat: 0, lng: 0, isNewLocal: true),
          SharedPinArrival(
            remoteId: 'good',
            lat: -12.5,
            lng: -50,
            isNewLocal: true,
          ),
        ],
      );

      expect(plan.payload, '/map?modo=foco&lat=-12.500000&lng=-50.000000');
    });
  });

  test('coordenada só na geometria entra no payload', () {
    final arrival = sharedPinArrivalFromRemote({
      'id': 'geo',
      'latitude': 0,
      'longitude': 0,
      'geometry': {
        'type': 'Point',
        'coordinates': [-47.2, -15.1],
      },
    });
    final plan = resolveSharedPinNotice(
      baselineReady: true,
      announcedIds: const [],
      arrivals: [arrival],
    );
    expect(plan.payload, '/map?modo=foco&lat=-15.100000&lng=-47.200000');
  });

  test('a primeira rodada grava os ids e não anuncia', () {
    final plan = planSharedPinPull(
      baselineReady: false,
      announcedIds: const [],
      currentUserId: 'me',
      fresh: const [
        SharedPinArrival(remoteId: 'new', lat: -10, lng: -40, isNewLocal: true),
      ],
      rows: const [
        {'id': 'mine', 'user_id': 'me', 'updated_at': '2026-01-01'},
        {'id': 'old', 'user_id': 'other', 'updated_at': '2026-01-02'},
        {
          'id': 'new',
          'user_id': 'other',
          'updated_at': '2026-01-03',
          'deleted_at': null,
        },
      ],
    );
    expect(plan.message, isNull);
    expect(plan.idsToStore, ['old', 'new']);
  });

  test('cap fica com os 200 ids mais recentes', () {
    final ids = [for (var i = 0; i < 205; i++) 'id-$i'];
    final capped = capSharedPinAnnouncedIds(ids);
    expect(capped, hasLength(200));
    expect(capped.first, 'id-5');
    expect(capped.last, 'id-204');
    expect(capSharedPinAnnouncedIds(['a', 'b', 'a']), ['b', 'a']);
  });
}
