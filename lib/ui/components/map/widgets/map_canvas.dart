import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/config/map_config.dart';

/// Widget base do FlutterMap.
/// Não observa providers — recebe tudo por parâmetros.
class MapCanvas extends StatelessWidget {
  final MapController mapController;
  final VoidCallback onMapReady;
  final Function(TapPosition, LatLng) onTap;
  final Function(TapPosition, LatLng)? onLongPress;
  final Function(MapCamera, bool) onPositionChanged;
  final List<Widget> children;
  final InteractionOptions? interactionOptions;
  final double maxZoom;
  final LatLng? initialCenter;
  final double? initialZoom;

  const MapCanvas({
    super.key,
    required this.mapController,
    required this.onMapReady,
    required this.onTap,
    this.onLongPress,
    required this.onPositionChanged,
    required this.children,
    this.interactionOptions,
    this.maxZoom = MapConfig.maxZoom,
    this.initialCenter,
    this.initialZoom,
  });

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        onMapReady: onMapReady,
        initialCenter: initialCenter ?? const LatLng(-23.5505, -46.6333),
        initialZoom: initialZoom ?? 14.0,
        minZoom: MapConfig.minZoom,
        maxZoom: maxZoom,
        // 🛡 IPA-123: background branco antes dos tiles carregarem
        backgroundColor: Colors.white,
        onTap: onTap,
        onLongPress: onLongPress,
        onPositionChanged: onPositionChanged,
        interactionOptions:
            interactionOptions ?? kPrivateMapExploreInteractionOptions,
      ),
      children: children,
    );
  }
}
