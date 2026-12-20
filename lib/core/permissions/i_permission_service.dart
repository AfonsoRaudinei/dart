/// Permissões tratadas via [permission_handler] (câmera e fotos).
///
/// **Localização:** não use este serviço — o app usa `LocationPermissionGate`
/// + Geolocator (`LocationService`, check-in, mapa, GPS Walk).
enum PermissionType { camera, photoLibrary }

enum PermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted, // iOS only
}

abstract class IPermissionService {
  Future<PermissionStatus> request(PermissionType type);
  Future<PermissionStatus> check(PermissionType type);
  Future<void> openSettings();
}