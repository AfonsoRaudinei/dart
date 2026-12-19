import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/ui/screens/map/controllers/map_viewport_controller.dart';
import 'package:soloforte_app/ui/screens/map/providers/map_session_camera_provider.dart';

void main() {
  const saved = MapSessionCamera(
    center: LatLng(-15.7801, -47.9292),
    zoom: 12.5,
  );

  group('política de restauração da câmera de sessão', () {
    test('primeira abertura não restaura', () {
      expect(
        shouldRestoreMapSessionCamera(saved: null, explicitCameraIntent: false),
        isFalse,
      );
      expect(
        resolveMapCanvasSessionCamera(saved: null, explicitCameraIntent: false),
        isNull,
      );
    });

    test('volta sem query restaura centro e zoom salvos', () {
      expect(
        shouldRestoreMapSessionCamera(
          saved: saved,
          explicitCameraIntent: false,
        ),
        isTrue,
      );
      expect(
        resolveMapCanvasSessionCamera(
          saved: saved,
          explicitCameraIntent: false,
        ),
        saved,
      );
    });

    test('intent explícito não restaura', () {
      expect(
        shouldRestoreMapSessionCamera(saved: saved, explicitCameraIntent: true),
        isFalse,
      );
      expect(
        resolveMapCanvasSessionCamera(saved: saved, explicitCameraIntent: true),
        isNull,
      );
    });

    test(
      'drawingId, modo=foco, modo=vinculo e story são destino explícito',
      () {
        expect(
          mapEntryHasExplicitCameraDestination(
            uri: Uri.parse('/map?drawingId=talhao-1'),
            hasStoryReturn: false,
          ),
          isTrue,
        );
        expect(
          mapEntryHasExplicitCameraDestination(
            uri: Uri.parse('/map?modo=foco&lat=-15&lng=-47'),
            hasStoryReturn: false,
          ),
          isTrue,
        );
        expect(
          mapEntryHasExplicitCameraDestination(
            uri: Uri.parse('/map?modo=vinculo&drawingId=field-1'),
            hasStoryReturn: false,
          ),
          isTrue,
        );
        expect(
          mapEntryHasExplicitCameraDestination(
            uri: Uri.parse('/map'),
            hasStoryReturn: true,
          ),
          isTrue,
        );
      },
    );

    test('query sem destino de câmera ainda restaura', () {
      expect(
        mapEntryHasExplicitCameraDestination(
          uri: Uri.parse('/map?modo=desenho&clienteId=c1'),
          hasStoryReturn: false,
        ),
        isFalse,
      );
      expect(
        mapEntryHasExplicitCameraDestination(
          uri: Uri.parse('/map?modo=visita&clienteId=c1'),
          hasStoryReturn: false,
        ),
        isFalse,
      );
      expect(
        mapEntryHasExplicitCameraDestination(
          uri: Uri.parse('/map?modo=ocorrencia'),
          hasStoryReturn: false,
        ),
        isFalse,
      );
      expect(
        mapEntryHasExplicitCameraDestination(
          uri: Uri.parse('/map?clienteId=c1'),
          hasStoryReturn: false,
        ),
        isFalse,
      );
      expect(
        shouldRestoreMapSessionCamera(
          saved: saved,
          explicitCameraIntent: mapEntryHasExplicitCameraDestination(
            uri: Uri.parse('/map?modo=desenho'),
            hasStoryReturn: false,
          ),
        ),
        isTrue,
      );
    });

    test('câmera default de São Paulo não é sessão útil', () {
      expect(
        isUsefulMapSessionCamera(
          center: kPrivateMapDefaultCenter,
          zoom: kPrivateMapDefaultZoom,
          viewportApplied: false,
          userMovedMap: false,
        ),
        isFalse,
      );
      expect(
        isDefaultPrivateMapCamera(
          kPrivateMapDefaultCenter,
          kPrivateMapDefaultZoom,
        ),
        isTrue,
      );
    });

    test('viewport aplicado ou pan do usuário torna a câmera útil', () {
      expect(
        isUsefulMapSessionCamera(
          center: kPrivateMapDefaultCenter,
          zoom: kPrivateMapDefaultZoom,
          viewportApplied: true,
          userMovedMap: false,
        ),
        isTrue,
      );
      expect(
        isUsefulMapSessionCamera(
          center: saved.center,
          zoom: saved.zoom,
          viewportApplied: false,
          userMovedMap: true,
        ),
        isTrue,
      );
    });
  });

  group('provider keepAlive da câmera de sessão', () {
    test('grava só câmera útil e ignora o default de boot', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      rememberMapSessionCamera(
        container: container,
        center: kPrivateMapDefaultCenter,
        zoom: kPrivateMapDefaultZoom,
        viewportApplied: false,
        userMovedMap: false,
      );
      expect(container.read(mapSessionCameraProvider), isNull);

      rememberMapSessionCamera(
        container: container,
        center: saved.center,
        zoom: saved.zoom,
        viewportApplied: true,
        userMovedMap: false,
      );
      expect(container.read(mapSessionCameraProvider)?.center, saved.center);
      expect(container.read(mapSessionCameraProvider)?.zoom, saved.zoom);
    });

    test('logout limpa a câmera salva', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      rememberMapSessionCamera(
        container: container,
        center: saved.center,
        zoom: saved.zoom,
        viewportApplied: true,
        userMovedMap: true,
      );
      expect(container.read(mapSessionCameraProvider), isNotNull);

      mapSessionCameraLogoutInvalidate(container);
      expect(container.read(mapSessionCameraProvider), isNull);
    });
  });

  group('restore só vale se este boot restaurou o canvas', () {
    test('sessão salva sozinha não pula viewport inicial nem reapply', () {
      expect(
        shouldSkipInitialViewportForSessionRestore(restoredThisBoot: false),
        isFalse,
      );
      expect(
        shouldSkipViewportReapply(
          explicitCameraIntentArmed: false,
          restoredThisBoot: false,
        ),
        isFalse,
      );
    });

    test('boot que restaurou pula GPS inicial e reapply', () {
      expect(
        shouldSkipInitialViewportForSessionRestore(restoredThisBoot: true),
        isTrue,
      );
      expect(
        shouldSkipViewportReapply(
          explicitCameraIntentArmed: false,
          restoredThisBoot: true,
        ),
        isTrue,
      );
    });

    test('apply consulta o flag deste boot, não só a sessão salva', () {
      final source = File(
        'lib/ui/screens/map/controllers/map_viewport_controller.dart',
      ).readAsStringSync();
      expect(source, contains('shouldSkipInitialViewportForSessionRestore'));
      expect(source, contains('restoredThisBoot'));
      expect(
        source.contains('saved: ref.read(mapSessionCameraProvider)'),
        isFalse,
      );
    });

    test('reapply não pula só porque há sessão salva', () {
      final source = File(
        'lib/ui/screens/map/widgets/map_performance_hosts.dart',
      ).readAsStringSync();
      expect(source, contains('shouldSkipViewportReapply'));
      expect(source, contains('restoredThisBoot'));
      expect(source.contains('shouldRestoreMapSessionCamera'), isFalse);
    });

    testWidgets(
      'apply após armed=false com sessão salva e boot sem restore não trata como restore',
      (tester) async {
        late WidgetRef widgetRef;
        final mapController = MapController();
        addTearDown(mapController.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: FlutterMap(
                mapController: mapController,
                options: const MapOptions(
                  initialCenter: kPrivateMapDefaultCenter,
                  initialZoom: kPrivateMapDefaultZoom,
                ),
                children: [
                  Consumer(
                    builder: (context, ref, _) {
                      widgetRef = ref;
                      ref.watch(viewportStateProvider);
                      ref.watch(explicitMapCameraIntentProvider);
                      return const SizedBox.shrink();
                    },
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        widgetRef.read(mapSessionCameraProvider.notifier).state = saved;
        widgetRef.read(mapSessionCameraBootStateProvider).restoredThisBoot =
            false;
        widgetRef.read(explicitMapCameraIntentProvider).armed = false;

        await MapViewportController.apply(
          ref: widgetRef,
          mapController: mapController,
          isMapReady: false,
          isMounted: true,
        );

        expect(
          widgetRef.read(viewportStateProvider),
          InitialViewportState.waitingForMap,
        );
      },
    );

    testWidgets('apply com restore deste boot pula GPS e marca applied', (
      tester,
    ) async {
      late WidgetRef widgetRef;
      final mapController = MapController();
      addTearDown(mapController.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: saved.center,
                initialZoom: saved.zoom,
              ),
              children: [
                Consumer(
                  builder: (context, ref, _) {
                    widgetRef = ref;
                    ref.watch(viewportStateProvider);
                    ref.watch(explicitMapCameraIntentProvider);
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      widgetRef.read(mapSessionCameraProvider.notifier).state = saved;
      widgetRef.read(mapSessionCameraBootStateProvider).restoredThisBoot = true;
      widgetRef.read(explicitMapCameraIntentProvider).armed = false;

      await MapViewportController.apply(
        ref: widgetRef,
        mapController: mapController,
        isMapReady: true,
        isMounted: true,
      );

      expect(
        widgetRef.read(viewportStateProvider),
        InitialViewportState.applied,
      );
      expect(mapController.camera.center.latitude, saved.center.latitude);
      expect(mapController.camera.zoom, saved.zoom);
    });

    testWidgets(
      'saveMapSessionCameraOnLeave no default não sobrescreve sessão se não restaurou',
      (tester) async {
        final mapController = MapController();
        addTearDown(mapController.dispose);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: FlutterMap(
              mapController: mapController,
              options: const MapOptions(
                initialCenter: kPrivateMapDefaultCenter,
                initialZoom: kPrivateMapDefaultZoom,
              ),
              children: const [],
            ),
          ),
        );
        await tester.pump();

        container.read(mapSessionCameraProvider.notifier).state = saved;

        saveMapSessionCameraOnLeave(
          container: container,
          mapController: mapController,
          restoredThisBoot: false,
        );

        expect(container.read(mapSessionCameraProvider)?.center, saved.center);
        expect(container.read(mapSessionCameraProvider)?.zoom, saved.zoom);
      },
    );
  });

  test('requestPermission aceita centerOnUser falso sem recentralizar', () {
    final handler = File(
      'lib/ui/screens/map/handlers/map_location_handler.dart',
    ).readAsStringSync();
    final screen = File(
      'lib/ui/screens/private_map_screen.dart',
    ).readAsStringSync();
    expect(handler, contains('bool centerOnUser = true'));
    expect(handler, contains('if (!centerOnUser)'));
    expect(
      screen,
      contains(
        '_requestLocationPermission(centerOnUser: !_restoreSessionCameraOnBoot)',
      ),
    );
  });
}
