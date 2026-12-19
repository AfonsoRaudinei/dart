import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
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
}
