import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:soloforte_app/core/permissions/location_permission_gate.dart';
import 'package:soloforte_app/modules/dashboard/services/location_service.dart';

part 'public_location_provider.g.dart';

/// Estado da localização pública
enum PublicLocationStatus {
  initial,
  loading,
  available,
  permissionDenied,
  serviceDisabled,
  error,
}

/// Modelo de dados de localização pública
class PublicLocationState {
  final PublicLocationStatus status;
  final LatLng? position;
  final String? errorMessage;

  const PublicLocationState({
    required this.status,
    this.position,
    this.errorMessage,
  });

  PublicLocationState copyWith({
    PublicLocationStatus? status,
    LatLng? position,
    String? errorMessage,
  }) {
    return PublicLocationState(
      status: status ?? this.status,
      position: position ?? this.position,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Provider de localização pública (isolado do mapa privado)
@riverpod
class PublicLocationNotifier extends _$PublicLocationNotifier {
  @override
  PublicLocationState build() {
    return const PublicLocationState(status: PublicLocationStatus.initial);
  }

  /// Solicita permissão e obtém localização do usuário
  Future<void> requestLocation() async {
    state = state.copyWith(status: PublicLocationStatus.loading);

    try {
      // 1. Verificar se o serviço de localização está habilitado
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        state = state.copyWith(
          status: PublicLocationStatus.serviceDisabled,
          errorMessage:
              'GPS desligado no aparelho. Ative a localização em Configurações.',
        );
        return;
      }

      // 2. Verificar permissão
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        // Solicitar permissão
        permission = await LocationPermissionGate.request();

        if (permission == LocationPermission.denied) {
          state = state.copyWith(
            status: PublicLocationStatus.permissionDenied,
            errorMessage:
                'Sem permissão de localização. Toque em Tentar de novo e permita o acesso.',
          );
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        state = state.copyWith(
          status: PublicLocationStatus.permissionDenied,
          errorMessage:
              'Localização bloqueada. Abra Configurações e permita o SoloForte.',
        );
        return;
      }

      // 3. Obter posição atual (ou última conhecida aceitável)
      final fix = await LocationService().getCurrentPosition();

      if (fix == null) {
        state = state.copyWith(
          status: PublicLocationStatus.error,
          errorMessage: 'Não achamos sua posição. Confira se o GPS está ligado.',
        );
        return;
      }

      state = state.copyWith(
        status: PublicLocationStatus.available,
        position: fix.position,
      );
    } catch (_) {
      state = state.copyWith(
        status: PublicLocationStatus.error,
        errorMessage:
            'Não achamos sua posição. Confira o GPS e toque em Tentar de novo.',
      );
    }
  }

  /// Limpa o estado de localização
  void clear() {
    state = const PublicLocationState(status: PublicLocationStatus.initial);
  }
}
