import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/state/hidden_occurrence_categories_state.dart';
import 'package:soloforte_app/core/state/hidden_occurrences_state.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/ui/components/map/widgets/isolated_marker_layers.dart';
import 'package:soloforte_app/ui/screens/map/layers/linked_consultant_field_layer.dart';

void main() {
  testWidgets(
    'IsolatedOccurrenceMarkersLayer não renderiza MarkerLayer quando showMarkers está desativado',
    (tester) async {
      final preferencesService = await _buildPreferencesService(
        showMarkers: false,
      );
      final occurrence = _buildOccurrence();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(preferencesService),
            occurrencesListProvider.overrideWith((ref) async => [occurrence]),
          ],
          child: MaterialApp(
            home: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(-10.25, -48.32),
                initialZoom: 14,
              ),
              children: [
                IsolatedOccurrenceMarkersLayer(onOccurrenceTap: (_) {}),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(MarkerLayer), findsNothing);
    },
  );

  testWidgets(
    'IsolatedOccurrenceMarkersLayer renderiza markers e encaminha tap da ocorrência',
    (tester) async {
      final preferencesService = await _buildPreferencesService(
        showMarkers: true,
      );
      final occurrence = _buildOccurrence();
      Occurrence? tappedOccurrence;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(preferencesService),
            occurrencesListProvider.overrideWith((ref) async => [occurrence]),
          ],
          child: MaterialApp(
            home: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(-10.25, -48.32),
                initialZoom: 14,
              ),
              children: [
                IsolatedOccurrenceMarkersLayer(
                  onOccurrenceTap: (selected) => tappedOccurrence = selected,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(MarkerLayer), findsOneWidget);

      await tester.tap(find.byType(GestureDetector).first);
      await tester.pump();

      expect(tappedOccurrence?.id, occurrence.id);
    },
  );

  testWidgets(
    'IsolatedOccurrenceMarkersLayer exclui marker quando excludedMarkerId coincide',
    (tester) async {
      final preferencesService = await _buildPreferencesService(
        showMarkers: true,
      );
      final occurrence = _buildOccurrence();
      final otherOccurrence = Occurrence(
        id: 'occ-2',
        type: 'Média',
        description: 'Outra ocorrência',
        lat: -10.26,
        long: -48.33,
        category: 'praga',
        createdAt: DateTime.utc(2026, 7, 21),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(preferencesService),
            occurrencesListProvider.overrideWith(
              (ref) async => [occurrence, otherOccurrence],
            ),
          ],
          child: MaterialApp(
            home: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(-10.25, -48.32),
                initialZoom: 14,
              ),
              children: [
                IsolatedOccurrenceMarkersLayer(
                  onOccurrenceTap: (_) {},
                  excludedMarkerId: occurrence.id,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
      expect(markerLayer.markers.length, 1);
      expect(
        (markerLayer.markers.first.key as ValueKey<String>).value,
        'occ_${otherOccurrence.id}',
      );
    },
  );

  testWidgets('vínculo não recoloca o plantio que o pin próprio já colapsou', (
    tester,
  ) async {
    final preferencesService = await _buildPreferencesService(
      showMarkers: true,
    );
    final first = _plantio(
      id: 'p1_cache_user',
      createdAt: DateTime.utc(2026, 11, 2),
      lat: -10.21,
      lng: -48.31,
    );
    final second = _plantio(
      id: 'p2_cache_user',
      createdAt: DateTime.utc(2026, 11, 6),
      lat: -10.28,
      lng: -48.36,
    );
    final container = ProviderContainer(
      overrides: [
        preferencesServiceProvider.overrideWithValue(preferencesService),
        occurrencesListProvider.overrideWith((ref) async => [first, second]),
        linkedConsultantMapClientsProvider.overrideWith(
          (ref) async => [
            _linkedClient([
              _linkedPlantio('p1', DateTime.utc(2026, 11, 2), -10.21, -48.31),
              _linkedPlantio('p2', DateTime.utc(2026, 11, 6), -10.28, -48.36),
            ]),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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

    List<String> keys() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .map((marker) => (marker.key! as ValueKey<String>).value)
        .toList();

    expect(keys(), ['occ_p2_cache_user']);

    container.read(hiddenOccurrencesProvider.notifier).hide('p2');
    await tester.pump();
    expect(keys(), ['occ_p1_cache_user']);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets('filtro de categoria tira o pino próprio e o do vínculo', (
    tester,
  ) async {
    LocalSessionIdentity.resetForTesting();
    addTearDown(LocalSessionIdentity.resetForTesting);
    LocalSessionIdentity.remember('user-a');
    final preferencesService = await _buildPreferencesService(
      showMarkers: true,
    );
    final own = _buildOccurrence();
    final container = ProviderContainer(
      overrides: [
        preferencesServiceProvider.overrideWithValue(preferencesService),
        occurrencesListProvider.overrideWith((ref) async => [own]),
        linkedConsultantMapClientsProvider.overrideWith(
          (ref) async => [
            _linkedClient([
              ProducerLinkedOccurrence(
                id: 'linked-agua',
                title: 'Água',
                createdAt: DateTime.utc(2026, 7, 21),
                latitude: -10.27,
                longitude: -48.34,
                category: 'agua',
                urgency: 'Média',
                description: 'Água',
                record: {
                  'id': 'linked-agua',
                  'category': 'agua',
                  'created_at': DateTime.utc(2026, 7, 21).toIso8601String(),
                  'updated_at': DateTime.utc(2026, 7, 21).toIso8601String(),
                },
              ),
            ]),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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

    List<String> keys() => tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .map((marker) => (marker.key! as ValueKey<String>).value)
        .toList();

    expect(keys(), containsAll(['occ_occ-1', 'occ_linked-agua']));

    container.read(hiddenOccurrenceCategoriesProvider.notifier).hide('doenca');
    await tester.pump();
    expect(keys(), ['occ_linked-agua']);

    container.read(hiddenOccurrenceCategoriesProvider.notifier).hide('agua');
    await tester.pump();
    expect(find.byType(MarkerLayer), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  testWidgets(
    'plantio próprio oculto por categoria não cobre o plantio do vínculo ainda visível',
    (tester) async {
      LocalSessionIdentity.resetForTesting();
      addTearDown(LocalSessionIdentity.resetForTesting);
      LocalSessionIdentity.remember('user-a');
      final preferencesService = await _buildPreferencesService(
        showMarkers: true,
      );
      final own = _plantio(
        id: 'p1_cache_user',
        createdAt: DateTime.utc(2026, 11, 6),
        lat: -10.28,
        lng: -48.36,
      );
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(preferencesService),
          occurrencesListProvider.overrideWith((ref) async => [own]),
          linkedConsultantMapClientsProvider.overrideWith(
            (ref) async => [
              _linkedClient([
                _linkedPlantio(
                  'p1',
                  DateTime.utc(2026, 11, 6),
                  -10.28,
                  -48.36,
                  categoriasJson: '["plantio","doenca"]',
                ),
              ]),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(-10.25, -48.32),
                initialZoom: 14,
              ),
              children: [
                IsolatedOccurrenceMarkersLayer(onOccurrenceTap: (_) {}),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      List<String> keys() => tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .map((marker) => (marker.key! as ValueKey<String>).value)
          .toList();

      expect(keys(), ['occ_p1_cache_user']);

      container
          .read(hiddenOccurrenceCategoriesProvider.notifier)
          .hide('plantio');
      await tester.pump();
      expect(keys(), ['occ_p1']);

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );
}

Future<PreferencesService> _buildPreferencesService({
  required bool showMarkers,
}) async {
  SharedPreferences.setMockInitialValues({'map_show_markers_v1': showMarkers});
  return PreferencesService(await SharedPreferences.getInstance());
}

Occurrence _buildOccurrence() {
  return Occurrence(
    id: 'occ-1',
    type: 'Alta',
    description: 'Ocorrência de teste',
    lat: -10.25,
    long: -48.32,
    category: 'doenca',
    createdAt: DateTime.utc(2026, 7, 20),
  );
}

Occurrence _plantio({
  required String id,
  required DateTime createdAt,
  required double lat,
  required double lng,
  String? categoriasJson,
}) {
  return Occurrence(
    id: id,
    type: 'Média',
    description: 'Plantio',
    category: 'plantio',
    categoriasJson: categoriasJson,
    status: 'confirmed',
    createdAt: createdAt,
    fieldId: 'talhao-3',
    safra: '2026/2027',
    lat: lat,
    long: lng,
    syncStatus: 'synced',
  );
}

ProducerLinkedOccurrence _linkedPlantio(
  String id,
  DateTime createdAt,
  double lat,
  double lng, {
  String? categoriasJson,
}) {
  return ProducerLinkedOccurrence(
    id: id,
    title: 'Plantio',
    createdAt: createdAt,
    latitude: lat,
    longitude: lng,
    category: 'plantio',
    urgency: 'Média',
    description: 'Plantio',
    record: {
      'id': id,
      'category': 'plantio',
      if (categoriasJson != null) 'categorias_json': categoriasJson,
      'field_id': 'talhao-3',
      'safra': '2026/2027',
      'status': 'confirmed',
      'created_at': createdAt.toIso8601String(),
      'updated_at': createdAt.toIso8601String(),
    },
  );
}

ProducerLinkedClient _linkedClient(List<ProducerLinkedOccurrence> occurrences) {
  return ProducerLinkedClient(
    link: ProducerClientLink(
      id: 'link-1',
      consultorUserId: 'dono',
      producerUserId: 'eu',
      clientId: 'cliente-1',
      status: 'active',
      expiresAt: DateTime.utc(2030),
      usedAt: DateTime.utc(2026),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
    name: 'Cliente',
    phone: null,
    email: null,
    city: null,
    state: null,
    farms: const [],
    reports: const [],
    occurrences: occurrences,
  );
}
