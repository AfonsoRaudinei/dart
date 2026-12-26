import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/core/contracts/i_drawing_visible_field_resolver.dart';
import 'package:soloforte_app/core/contracts/i_drawing_visible_field_resolver_provider.dart';
import 'package:soloforte_app/core/contracts/ndvi_latest_summary.dart';
import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/state/hidden_occurrence_categories_state.dart';
import 'package:soloforte_app/core/state/hidden_occurrences_state.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart'
    hide SyncStatus;
import 'package:soloforte_app/modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/modules/drawing/data/repositories/drawing_repository.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_visible_field_id.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/ui/components/map/map_talhao_selection_toolbar.dart';
import 'package:soloforte_app/ui/components/map/providers/marker_providers.dart';
import 'package:soloforte_app/ui/components/map/widgets/isolated_marker_layers.dart';
import 'package:soloforte_app/ui/components/shared_clients/shared_clients_section.dart';
import 'package:soloforte_app/ui/screens/map/layers/field_ndvi_overlay_layer.dart';
import 'package:soloforte_app/ui/screens/map/layers/linked_consultant_field_layer.dart';
import 'package:soloforte_app/ui/screens/map/layers/linked_field_mirror.dart';
import 'package:soloforte_app/ui/screens/map/providers/visible_map_field_id_provider.dart';

/// Repositório só em memória: nenhum teste grava desenho no aparelho.
class _MemoryDrawingRepo extends DrawingRepository {
  _MemoryDrawingRepo(this.features);

  List<DrawingFeature> features;

  @override
  Future<List<DrawingFeature>> getAllFeatures() async => List.of(features);

  @override
  Future<List<DrawingFeature>> getActiveLinkedMirrors() async => const [];

  @override
  Future<void> saveFeature(DrawingFeature feature) async {}

  @override
  Future<DrawingFeature?> getFeatureById(String id) async {
    for (final feature in features) {
      if (feature.id == id) return feature;
    }
    return null;
  }

  @override
  Future<Set<String>> loadMaterializedSharedSourceClientIds() async => {};
}

class _PingDrawingController extends DrawingController {
  _PingDrawingController(_MemoryDrawingRepo repo) : super(repository: repo);

  void ping() => notifyListeners();
}

class _PassthroughVisibleFieldResolver implements IDrawingVisibleFieldResolver {
  const _PassthroughVisibleFieldResolver();

  @override
  Future<String?> resolveVisibleFieldId(String fieldId) async => fieldId;
}

class _RebuildProbe {
  int count = 0;

  void attach(Type type) {
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget.runtimeType == type) count++;
    };
  }

  void detach() {
    debugOnRebuildDirtyWidget = null;
  }
}

DrawingFeature _squareFeature({
  String id = 'f1',
  String nome = 'T1',
  double west = 0,
  double south = 0,
  bool ativo = true,
}) {
  final now = DateTime(2026);
  return DrawingFeature(
    id: id,
    geometry: DrawingPolygon(
      coordinates: [
        [
          [west, south],
          [west + 2, south],
          [west + 2, south + 2],
          [west, south + 2],
          [west, south],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: nome,
      tipo: DrawingType.talhao,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.rascunho,
      autorId: 'user-1',
      autorTipo: AuthorType.consultor,
      areaHa: 1,
      versao: 1,
      ativo: ativo,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.synced,
    ),
  );
}

Occurrence _occurrence({String id = 'occ-1', String category = 'doenca'}) {
  return Occurrence(
    id: id,
    type: 'Alta',
    description: 'Ocorrência de teste',
    lat: -10.25,
    long: -48.32,
    category: category,
    createdAt: DateTime.utc(2026, 7, 20),
  );
}

Future<PreferencesService> _prefs({bool showMarkers = true}) async {
  SharedPreferences.setMockInitialValues({'map_show_markers_v1': showMarkers});
  return PreferencesService(await SharedPreferences.getInstance());
}

List<String> _markerKeys(WidgetTester tester) {
  final layers = find.byType(MarkerLayer);
  if (layers.evaluate().isEmpty) return const [];
  return tester
      .widget<MarkerLayer>(layers)
      .markers
      .map((marker) => (marker.key! as ValueKey<String>).value)
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
  });

  late _RebuildProbe probe;

  setUp(() {
    probe = _RebuildProbe();
    debugVisibleOccurrenceMapMarkersComputeCount = 0;
  });

  tearDown(() {
    probe.detach();
    LocalSessionIdentity.resetForTesting();
  });

  group('IsolatedOccurrenceMarkersLayer', () {
    testWidgets(
      'esconde cópia _cache_ e volta a mostrar quando a visibilidade muda',
      (tester) async {
        LocalSessionIdentity.remember('user-a');
        final prefs = await _prefs();
        final cached = _occurrence(id: 'occ-1_cache_user-a');
        final other = _occurrence(id: 'occ-2', category: 'agua');
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            occurrencesListProvider.overrideWith(
              (ref) async => [cached, other],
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

        expect(
          _markerKeys(tester),
          containsAll(['occ_occ-1_cache_user-a', 'occ_occ-2']),
        );

        container.read(hiddenOccurrencesProvider.notifier).hide('occ-1');
        await tester.pump();
        expect(_markerKeys(tester), ['occ_occ-2']);

        container.read(hiddenOccurrencesProvider.notifier).show('occ-1');
        await tester.pump();
        expect(
          _markerKeys(tester),
          containsAll(['occ_occ-1_cache_user-a', 'occ_occ-2']),
        );

        container
            .read(hiddenOccurrenceCategoriesProvider.notifier)
            .hide('agua');
        await tester.pump();
        expect(_markerKeys(tester), ['occ_occ-1_cache_user-a']);

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );

    testWidgets('rebuild do pai com os mesmos dados mantém os pinos visíveis', (
      tester,
    ) async {
      final prefs = await _prefs();
      final occurrence = _occurrence();
      final container = ProviderContainer(
        overrides: [
          preferencesServiceProvider.overrideWithValue(prefs),
          occurrencesListProvider.overrideWith((ref) async => [occurrence]),
        ],
      );
      final hostKey = GlobalKey<_HostState>();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _Host(
              key: hostKey,
              builder: (host) => FlutterMap(
                options: const MapOptions(
                  initialCenter: LatLng(-10.25, -48.32),
                  initialZoom: 14,
                ),
                children: [
                  // Tear-off de método: instância nova a cada build, como
                  // `_handleOccurrencePinTap` em PrivateMapScreen.
                  IsolatedOccurrenceMarkersLayer(
                    onOccurrenceTap: host.handleOccurrenceTap,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_markerKeys(tester), ['occ_occ-1']);

      probe.attach(IsolatedOccurrenceMarkersLayer);
      probe.count = 0;
      final computesBefore = debugVisibleOccurrenceMapMarkersComputeCount;
      hostKey.currentState!.bump();
      await tester.pump();
      final parentRebuilds = probe.count;
      final computesAfterParent = debugVisibleOccurrenceMapMarkersComputeCount;
      probe.detach();

      debugPrint('ANTES/DEPOIS occurrence parent rebuilds=$parentRebuilds');
      debugPrint(
        'ANTES/DEPOIS occurrence computes parent=$computesBefore->$computesAfterParent',
      );
      expect(parentRebuilds, greaterThan(0));
      expect(
        computesAfterParent,
        computesBefore,
        reason: 'rebuild do pai com os mesmos dados não remonta os pinos',
      );
      expect(_markerKeys(tester), ['occ_occ-1']);

      container.read(hiddenOccurrencesProvider.notifier).hide('occ-1');
      await tester.pump();
      expect(_markerKeys(tester), isEmpty);
      expect(
        debugVisibleOccurrenceMapMarkersComputeCount,
        greaterThan(computesAfterParent),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    });

    testWidgets(
      'callback de outra instância produz pinos que chamam o callback novo',
      (tester) async {
        final prefs = await _prefs();
        final occurrence = _occurrence();
        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            occurrencesListProvider.overrideWith((ref) async => [occurrence]),
          ],
        );
        final first = _TapSink();
        final second = _TapSink();

        Future<void> pumpWith(_TapSink sink) {
          return tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                home: FlutterMap(
                  options: const MapOptions(
                    initialCenter: LatLng(-10.25, -48.32),
                    initialZoom: 14,
                  ),
                  children: [
                    IsolatedOccurrenceMarkersLayer(
                      onOccurrenceTap: sink.handleOccurrenceTap,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        await pumpWith(first);
        await tester.pumpAndSettle();
        expect(_markerKeys(tester), ['occ_occ-1']);

        await pumpWith(second);
        await tester.pumpAndSettle();
        expect(_markerKeys(tester), ['occ_occ-1']);

        await tester.tap(find.byType(GestureDetector).first);
        await tester.pump();

        expect(first.tapped, isNull);
        expect(second.tapped?.id, occurrence.id);

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );
  });

  group('drawingControllerProvider.select', () {
    testWidgets(
      'toolbar do talhão ignora notify irrelevante e some no multi-select',
      (tester) async {
        final feature = _squareFeature();
        final repo = _MemoryDrawingRepo([feature]);
        final controller = _PingDrawingController(repo);
        addTearDown(controller.dispose);
        await controller.loadFeatures();
        controller.selectFeature(feature);

        final mapController = MapController();
        addTearDown(mapController.dispose);
        await tester.binding.setSurfaceSize(const Size(800, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              drawingControllerProvider.overrideWith((ref) => controller),
              drawingVisibleFieldResolverProvider.overrideWithValue(
                const _PassthroughVisibleFieldResolver(),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: FlutterMap(
                  mapController: mapController,
                  options: const MapOptions(
                    initialCenter: LatLng(0.8, 0.8),
                    initialZoom: 16,
                  ),
                  children: [
                    MapTalhaoSelectionToolbar(
                      mapController: mapController,
                      setSheetState: (_, __) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const Key('map_talhao_toolbar_edit_geometry')),
          findsOneWidget,
        );

        probe.attach(MapTalhaoSelectionToolbar);
        probe.count = 0;
        controller.ping();
        await tester.pump();
        final irrelevantRebuilds = probe.count;
        probe.detach();

        debugPrint(
          'ANTES/DEPOIS toolbar irrelevant rebuilds=$irrelevantRebuilds',
        );
        expect(
          irrelevantRebuilds,
          0,
          reason:
              'notify sem mudança de seleção/estado não deve rebuildar a toolbar',
        );
        expect(
          find.byKey(const Key('map_talhao_toolbar_edit_geometry')),
          findsOneWidget,
        );

        controller.setMultiSelectEnabled(true);
        await tester.pump();
        expect(
          find.byKey(const Key('map_talhao_toolbar_edit_geometry')),
          findsNothing,
        );

        controller.setMultiSelectEnabled(false);
        controller.selectFeature(feature);
        await tester.pump();
        expect(
          find.byKey(const Key('map_talhao_toolbar_edit_geometry')),
          findsOneWidget,
        );
      },
    );

    testWidgets('toolbar acompanha troca da feature selecionada', (
      tester,
    ) async {
      final first = _squareFeature(id: 'f1', nome: 'T1');
      final second = _squareFeature(id: 'f2', nome: 'T2', west: 4);
      final repo = _MemoryDrawingRepo([first, second]);
      final controller = _PingDrawingController(repo);
      addTearDown(controller.dispose);
      await controller.loadFeatures();
      controller.selectFeature(first);

      final mapController = MapController();
      addTearDown(mapController.dispose);
      await tester.binding.setSurfaceSize(const Size(800, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            drawingControllerProvider.overrideWith((ref) => controller),
            drawingVisibleFieldResolverProvider.overrideWithValue(
              const _PassthroughVisibleFieldResolver(),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: FlutterMap(
                mapController: mapController,
                options: const MapOptions(
                  initialCenter: LatLng(0.8, 0.8),
                  initialZoom: 16,
                ),
                children: [
                  MapTalhaoSelectionToolbar(
                    mapController: mapController,
                    setSheetState: (_, __) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(controller.selectedFeature?.id, 'f1');
      expect(find.byKey(const Key('map_talhao_toolbar_ndvi')), findsOneWidget);

      controller.selectFeature(second);
      await tester.pump();
      expect(controller.selectedFeature?.id, 'f2');
      expect(find.byKey(const Key('map_talhao_toolbar_ndvi')), findsOneWidget);
    });

    testWidgets(
      'overlay NDVI ignora notify irrelevante e redesenha quando a geometria muda',
      (tester) async {
        final feature = _squareFeature();
        final repo = _MemoryDrawingRepo([feature]);
        final controller = _PingDrawingController(repo);
        addTearDown(controller.dispose);
        debugPrint('NDVI step: controller created');
        await controller.loadFeatures();
        debugPrint('NDVI step: features=${controller.features.length}');

        final png = File(
          '${Directory.systemTemp.path}/soloforte_ndvi_rebuild_test.png',
        );
        png.writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
          ),
        );
        addTearDown(() {
          if (png.existsSync()) png.deleteSync();
        });
        debugPrint('NDVI step: png written');

        final container = ProviderContainer(
          overrides: [
            drawingControllerProvider.overrideWith((ref) => controller),
            drawingVisibleFieldResolverProvider.overrideWithValue(
              const _PassthroughVisibleFieldResolver(),
            ),
            mapNdviOverlaySummaryProvider.overrideWith(
              (ref) async => NdviLatestSummary(
                imageDate: DateTime.utc(2026, 12, 1),
                ndviMean: 0.6,
                ndviMin: 0.2,
                ndviMax: 0.8,
                sourceLabel: 'teste',
                source: 'sentinel',
                isColormap: true,
                localPath: png.path,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        container.read(mapNdviOverlayFieldIdProvider.notifier).state = 'f1';
        debugPrint('NDVI step: pumping widget');

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: FlutterMap(
                options: const MapOptions(
                  initialCenter: LatLng(1, 1),
                  initialZoom: 14,
                ),
                children: const [
                  FieldNdviOverlayLayer(),
                  FieldNdviColorLegendLayer(),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        debugPrint('NDVI step: pumped');
        expect(find.byKey(const Key('map-ndvi-overlay')), findsOneWidget);

        probe.attach(FieldNdviOverlayLayer);
        probe.count = 0;
        controller.ping();
        await tester.pump();
        final overlayRebuilds = probe.count;
        probe.detach();

        probe.attach(FieldNdviColorLegendLayer);
        probe.count = 0;
        controller.ping();
        await tester.pump();
        final legendRebuilds = probe.count;
        probe.detach();

        debugPrint(
          'ANTES/DEPOIS ndvi overlay rebuilds=$overlayRebuilds legend=$legendRebuilds',
        );
        expect(overlayRebuilds, 0);
        expect(legendRebuilds, 0);
        expect(find.byKey(const Key('map-ndvi-overlay')), findsOneWidget);

        repo.features = [_squareFeature(west: 3, south: 3)];
        await controller.loadFeatures();
        await tester.pump();
        expect(find.byKey(const Key('map-ndvi-overlay')), findsOneWidget);
        expect(
          ndviOverlayRingsForField(
            controller.features,
            'f1',
          ).first.first.longitude,
          3,
        );
      },
    );

    test(
      'visibleMapFieldIdProvider não recomputa em notify irrelevante e atualiza com as features',
      () async {
        final feature = _squareFeature();
        final repo = _MemoryDrawingRepo([feature]);
        final controller = _PingDrawingController(repo);
        addTearDown(controller.dispose);
        await controller.loadFeatures();

        var resolves = 0;
        final container = ProviderContainer(
          overrides: [
            drawingControllerProvider.overrideWith((ref) => controller),
            drawingVisibleFieldResolverProvider.overrideWithValue(
              _CountingResolver(() => resolves++),
            ),
          ],
        );
        addTearDown(container.dispose);

        expect(
          await container.read(visibleMapFieldIdProvider('f1').future),
          'f1',
        );
        final afterFirst = resolves;
        expect(afterFirst, greaterThan(0));

        controller.ping();
        await Future<void>.delayed(Duration.zero);
        expect(
          await container.read(visibleMapFieldIdProvider('f1').future),
          'f1',
        );
        debugPrint(
          'ANTES/DEPOIS visibleMapFieldId resolves after ping=$resolves first=$afterFirst',
        );
        expect(
          resolves,
          afterFirst,
          reason: 'notify sem mudança de features não deve resolver de novo',
        );

        repo.features = [_squareFeature(id: 'f2')];
        await controller.loadFeatures();
        expect(
          await container.read(visibleMapFieldIdProvider('f2').future),
          'f2',
        );
        expect(resolves, greaterThan(afterFirst));
      },
    );

    test(
      'visibleMapFieldIdProvider re-resolve id inativo depois de loadFeatures',
      () async {
        final active = _squareFeature(id: 'novo', nome: 'Th 2');
        final inactive = _squareFeature(
          id: 'antigo',
          nome: 'Talhão 6',
          ativo: false,
        );
        final repo = _MemoryDrawingRepo([active]);
        final controller = _PingDrawingController(repo);
        addTearDown(controller.dispose);
        await controller.loadFeatures();

        var resolves = 0;
        final container = ProviderContainer(
          overrides: [
            drawingControllerProvider.overrideWith((ref) => controller),
            drawingVisibleFieldResolverProvider.overrideWithValue(
              _StoredAwareResolver(repo, controller, () => resolves++),
            ),
          ],
        );
        addTearDown(container.dispose);

        expect(
          await container.read(visibleMapFieldIdProvider('antigo').future),
          'antigo',
          reason: 'sem o tombstone no repositório o id cru permanece',
        );
        final afterFirst = resolves;
        expect(afterFirst, greaterThan(0));
        expect(controller.features.map((feature) => feature.id), ['novo']);

        final activeKeyBefore = visibleMapFieldFeaturesSelectKey(controller);
        repo.features = [active, inactive];
        await controller.loadFeatures();
        expect(
          controller.features.map((feature) => feature.id),
          ['novo'],
          reason: 'loadFeatures materializa o inativo sem mudar as ativas',
        );
        expect(
          visibleMapFieldFeaturesSelectKey(controller),
          activeKeyBefore,
          reason: 'o recorte das ativas não muda quando só entra o tombstone',
        );

        expect(
          await container.read(visibleMapFieldIdProvider('antigo').future),
          'novo',
        );
        expect(
          resolves,
          greaterThan(afterFirst),
          reason:
              'id inativo precisa re-resolver depois que loadFeatures grava o tombstone',
        );
      },
    );

    testWidgets(
      'camada do vínculo ignora notify irrelevante e some quando a cópia entra',
      (tester) async {
        final prefs = await _prefs();
        final repo = _MemoryDrawingRepo([]);
        final controller = _PingDrawingController(repo);
        addTearDown(controller.dispose);
        await controller.loadFeatures();

        const geometry =
            '{"type":"Polygon","coordinates":[[[-48.32,-10.25],[-48.31,-10.25],[-48.31,-10.24],[-48.32,-10.24],[-48.32,-10.25]]]}';
        final client = ProducerLinkedClient(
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
            // Sem share.fields a camada não adota a cópia sozinha; o polígono
            // remoto permanece até o teste chamar adoptLinkedMirrors.
            share: const ProducerShareSelection(fields: false),
          ),
          name: 'Cliente',
          phone: null,
          email: null,
          city: null,
          state: null,
          farms: const [
            ProducerLinkedFarm(
              id: 'farm-1',
              name: 'Fazenda',
              city: null,
              state: null,
              areaHa: 10,
              fields: [
                ProducerLinkedField(
                  id: 'field-1',
                  name: 'Talhão 1',
                  areaHa: 10,
                  geometryJson: geometry,
                ),
              ],
            ),
          ],
          reports: const [],
        );

        final container = ProviderContainer(
          overrides: [
            preferencesServiceProvider.overrideWithValue(prefs),
            drawingControllerProvider.overrideWith((ref) => controller),
            linkedConsultantMapClientsProvider.overrideWith(
              (ref) async => [client],
            ),
            materializedSharedSourceIdsProvider.overrideWith(
              (ref) async => <String>{},
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: FlutterMap(
                options: const MapOptions(
                  initialCenter: LatLng(-10.245, -48.315),
                  initialZoom: 14,
                ),
                children: const [LinkedConsultantFieldLayer()],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.byWidgetPredicate((widget) => widget is PolygonLayer),
          findsOneWidget,
        );

        probe.attach(LinkedConsultantFieldLayer);
        probe.count = 0;
        controller.ping();
        await tester.pump();
        final irrelevantRebuilds = probe.count;
        probe.detach();

        debugPrint(
          'ANTES/DEPOIS linked layer irrelevant rebuilds=$irrelevantRebuilds',
        );
        expect(irrelevantRebuilds, 0);
        expect(
          find.byWidgetPredicate((widget) => widget is PolygonLayer),
          findsOneWidget,
        );

        final mirrors = linkedMirrorFeaturesFromClients([
          ProducerLinkedClient(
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
            name: client.name,
            phone: null,
            email: null,
            city: null,
            state: null,
            farms: client.farms,
            reports: const [],
          ),
        ]);
        expect(mirrors, isNotEmpty);
        await controller.adoptLinkedMirrors(mirrors);
        await tester.pump();
        expect(controller.linkedMirrorCovers('field-1'), isTrue);
        expect(
          find.byWidgetPredicate((widget) => widget is PolygonLayer),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );
  });
}

class _CountingResolver implements IDrawingVisibleFieldResolver {
  _CountingResolver(this.onResolve);

  final void Function() onResolve;

  @override
  Future<String?> resolveVisibleFieldId(String fieldId) async {
    onResolve();
    return fieldId;
  }
}

/// Espelha o resolver de produção: ativas primeiro, depois o registro gravado.
class _StoredAwareResolver implements IDrawingVisibleFieldResolver {
  _StoredAwareResolver(this.repo, this.controller, this.onResolve);

  final _MemoryDrawingRepo repo;
  final DrawingController controller;
  final void Function() onResolve;

  @override
  Future<String?> resolveVisibleFieldId(String fieldId) async {
    onResolve();
    final active = controller.features;
    final fromActive = resolveVisibleDrawingId(
      fieldId: fieldId,
      activeFeatures: active,
    );
    if (fromActive != null) return fromActive;
    final stored = await repo.getFeatureById(fieldId);
    return resolveVisibleDrawingId(
      fieldId: fieldId,
      activeFeatures: active,
      storedById: stored,
    );
  }
}

class _Host extends StatefulWidget {
  const _Host({super.key, required this.builder});

  final Widget Function(_HostState host) builder;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  void bump() => setState(() {});

  void handleOccurrenceTap(Occurrence _) {}

  @override
  Widget build(BuildContext context) {
    return widget.builder(this);
  }
}

class _TapSink {
  Occurrence? tapped;

  void handleOccurrenceTap(Occurrence occurrence) {
    tapped = occurrence;
  }
}
