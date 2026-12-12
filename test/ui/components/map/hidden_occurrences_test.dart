import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/state/hidden_occurrences_state.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/widgets/occurrence_hide_from_map_button.dart';
import 'package:soloforte_app/ui/components/map/widgets/isolated_marker_layers.dart';

void main() {
  late PreferencesService prefs;

  setUp(() async {
    LocalSessionIdentity.resetForTesting();
    SharedPreferences.setMockInitialValues({});
    prefs = PreferencesService(await SharedPreferences.getInstance());
  });
  tearDown(LocalSessionIdentity.resetForTesting);

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    c.listen(hiddenOccurrencesProvider, (_, _) {});
    return c;
  }

  test('a escolha continua depois de reabrir, e cópia conta como original', () {
    LocalSessionIdentity.remember('user-a');
    container()
        .read(hiddenOccurrencesProvider.notifier)
        .hide('occ-1_cache_user-a');

    final reopened = container();
    expect(reopened.read(hiddenOccurrencesProvider), {'occ-1'});

    reopened.read(hiddenOccurrencesProvider.notifier).show('occ-1');
    expect(container().read(hiddenOccurrencesProvider), isEmpty);
  });

  test('a escolha de um usuário não passa para outro', () {
    LocalSessionIdentity.remember('user-a');
    container().read(hiddenOccurrencesProvider.notifier).hide('occ-1');

    LocalSessionIdentity.remember('user-b');
    expect(container().read(hiddenOccurrencesProvider), isEmpty);
  });

  testWidgets('mapa tira só o pino oculto e o devolve', (tester) async {
    final c = ProviderContainer(
      overrides: [
        preferencesServiceProvider.overrideWithValue(prefs),
        occurrencesListProvider.overrideWith(
          (ref) async => [_occurrence('occ-1'), _occurrence('occ-2')],
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(-10.25, -48.32),
              initialZoom: 14,
            ),
            children: [IsolatedOccurrenceMarkersLayer(onOccurrenceTap: (_) {})],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    List<Key?> keys() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .map((m) => m.key)
        .toList();

    c.read(hiddenOccurrencesProvider.notifier).hide('occ-1');
    await tester.pump();
    expect(keys(), [const ValueKey('occ_occ-2')]);

    c.read(hiddenOccurrencesProvider.notifier).show('occ-1');
    await tester.pump();
    expect(keys(), hasLength(2));

    // O SyncOrchestrator lido pela camada cria um timer periódico.
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });

  testWidgets('botão da ficha oculta, fecha e permite desfazer', (
    tester,
  ) async {
    final c = ProviderContainer(
      overrides: [preferencesServiceProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    c.listen(hiddenOccurrencesProvider, (_, _) {});

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) =>
                      const OccurrenceHideFromMapButton(occurrenceId: 'occ-1'),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ocultar do mapa'));
    await tester.pumpAndSettle();

    expect(find.byType(OccurrenceHideFromMapButton), findsNothing);
    expect(c.read(hiddenOccurrencesProvider), {'occ-1'});

    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(c.read(hiddenOccurrencesProvider), isEmpty);
  });
}

Occurrence _occurrence(String id) => Occurrence(
  id: id,
  type: 'media',
  description: 'teste',
  lat: -10.25,
  long: -48.32,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  syncStatus: 'local_only',
);
