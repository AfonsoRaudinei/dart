import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/session/session_controller.dart';
import '../../../../core/state/map_ui_providers.dart';

/// Centro padrão do [MapCanvas] privado (São Paulo) antes do viewport inicial.
const LatLng kPrivateMapDefaultCenter = LatLng(-23.5505, -46.6333);

/// Zoom padrão do [MapCanvas] privado antes do viewport inicial.
const double kPrivateMapDefaultZoom = 14.0;

/// Última câmera útil do mapa privado nesta sessão (memória, sem disco).
class MapSessionCamera {
  final LatLng center;
  final double zoom;

  const MapSessionCamera({required this.center, required this.zoom});
}

/// Câmera da sessão: keepAlive para sobreviver à destruição de [PrivateMapScreen].
final mapSessionCameraProvider = StateProvider<MapSessionCamera?>(
  (ref) => null,
);

/// Este boot do mapa privado restaurou a câmera da sessão no canvas.
/// Ter [mapSessionCameraProvider] preenchido não basta: drawingId/foco/vínculo
/// nascem em São Paulo e, se o foco falha, o fallback GPS/fazenda deve seguir.
class MapSessionCameraBootState {
  bool restoredThisBoot = false;
}

final mapSessionCameraBootStateProvider = Provider<MapSessionCameraBootState>(
  (ref) => MapSessionCameraBootState(),
);

@visibleForTesting
void mapSessionCameraLogoutInvalidate(dynamic ref) {
  ref.read(mapSessionCameraProvider.notifier).state = null;
  ref.read(mapSessionCameraBootStateProvider).restoredThisBoot = false;
}

// ignore: unused_element
final _mapSessionCameraLogoutRegistration = () {
  SessionController.registerLogoutInvalidation(
    key: 'mapSessionCameraProvider',
    invalidate: mapSessionCameraLogoutInvalidate,
  );
  return true;
}();

/// Destino de câmera já conhecido na URI ou na volta da story.
bool mapEntryHasExplicitCameraDestination({
  required Uri uri,
  required bool hasStoryReturn,
}) {
  if (hasStoryReturn) return true;
  final drawingId = uri.queryParameters['drawingId'];
  if (drawingId != null && drawingId.isNotEmpty) return true;
  final modo = uri.queryParameters['modo'];
  return modo == 'foco' || modo == 'vinculo';
}

bool isDefaultPrivateMapCamera(LatLng center, double zoom) {
  return center.latitude == kPrivateMapDefaultCenter.latitude &&
      center.longitude == kPrivateMapDefaultCenter.longitude &&
      zoom == kPrivateMapDefaultZoom;
}

/// Só grava câmera depois que o viewport valeu ou o usuário mexeu no mapa.
/// O default de São Paulo, sem isso, não é sessão útil.
bool isUsefulMapSessionCamera({
  required LatLng center,
  required double zoom,
  required bool viewportApplied,
  required bool userMovedMap,
}) {
  if (viewportApplied || userMovedMap) return true;
  return false;
}

bool shouldRestoreMapSessionCamera({
  required MapSessionCamera? saved,
  required bool explicitCameraIntent,
}) {
  if (saved == null) return false;
  if (explicitCameraIntent) return false;
  return true;
}

/// GPS/fazenda iniciais só cedem se ESTE boot restaurou a câmera no canvas.
bool shouldSkipInitialViewportForSessionRestore({
  required bool restoredThisBoot,
}) {
  return restoredThisBoot;
}

bool shouldSkipViewportReapply({
  required bool explicitCameraIntentArmed,
  required bool restoredThisBoot,
}) {
  if (explicitCameraIntentArmed) return true;
  return restoredThisBoot;
}

MapSessionCamera? resolveMapCanvasSessionCamera({
  required MapSessionCamera? saved,
  required bool explicitCameraIntent,
}) {
  if (!shouldRestoreMapSessionCamera(
    saved: saved,
    explicitCameraIntent: explicitCameraIntent,
  )) {
    return null;
  }
  return saved;
}

void rememberMapSessionCamera({
  required ProviderContainer container,
  required LatLng center,
  required double zoom,
  required bool viewportApplied,
  required bool userMovedMap,
}) {
  if (!isUsefulMapSessionCamera(
    center: center,
    zoom: zoom,
    viewportApplied: viewportApplied,
    userMovedMap: userMovedMap,
  )) {
    return;
  }
  container.read(mapSessionCameraProvider.notifier).state = MapSessionCamera(
    center: center,
    zoom: zoom,
  );
}

/// Backup no dispose: o [MapController] ainda vale; o viewport autoDispose pode
/// já ter sumido. Não troca sessão útil pelo default de São Paulo se este boot
/// não restaurou o canvas e o mapa continua no default (foco falhou, sem pan).
void saveMapSessionCameraOnLeave({
  required ProviderContainer container,
  required MapController mapController,
  required bool restoredThisBoot,
}) {
  try {
    final camera = mapController.camera;
    final existing = container.read(mapSessionCameraProvider);
    final atDefault = isDefaultPrivateMapCamera(camera.center, camera.zoom);
    if (atDefault && !restoredThisBoot) {
      return;
    }
    if (existing == null && atDefault) {
      return;
    }
    container.read(mapSessionCameraProvider.notifier).state = MapSessionCamera(
      center: camera.center,
      zoom: camera.zoom,
    );
  } catch (_) {
    // Controller já disposed — a última publicação útil permanece.
  }
}

/// Arma o intent mutável (seguro no build) quando a volta deve restaurar.
/// Não escreve [viewportStateProvider] aqui: StateProvider no build notifica.
bool armMapSessionCameraRestoreIfNeeded({
  required WidgetRef ref,
  required Uri uri,
  required bool hasStoryReturn,
}) {
  final explicit = mapEntryHasExplicitCameraDestination(
    uri: uri,
    hasStoryReturn: hasStoryReturn,
  );
  final restore = shouldRestoreMapSessionCamera(
    saved: ref.read(mapSessionCameraProvider),
    explicitCameraIntent: explicit,
  );
  ref.read(mapSessionCameraBootStateProvider).restoredThisBoot = restore;
  if (restore) {
    ref.read(explicitMapCameraIntentProvider).armed = true;
  }
  return restore;
}
