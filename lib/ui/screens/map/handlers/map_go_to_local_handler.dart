import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/state/map_ui_providers.dart';
import '../../../../core/utils/coordinate_parser.dart';
import '../../../../core/utils/google_maps_link_parser.dart';
import '../../../../modules/map/presentation/providers/map_location_mode_provider.dart';
import '../../../components/map/map_camera_ease.dart';
import '../../../components/map/map_coordinate_search_sheet.dart';
import '../../../components/map/map_municipality_search_sheet.dart';
import 'map_location_handler.dart';

/// Abre busca por coordenada ou município e move a câmera do mapa.
abstract final class MapGoToLocalHandler {
  /// Para o follow GPS e marca intenção explícita de câmera antes de [MapCameraEase.move].
  static void prepareExplicitGoToLocalCamera({
    required WidgetRef ref,
    required MapController mapController,
  }) {
    ref.read(mapLocationModeProvider.notifier).state = MapLocationMode.idle;
    MapLocationHandler.stopFollowing(mapController: mapController);
    ref.read(explicitMapCameraIntentProvider).armed = true;
    ref.read(viewportStateProvider.notifier).state =
        InitialViewportState.applied;
  }

  static Future<void> openCoordinateSearch({
    required BuildContext context,
    required WidgetRef ref,
    required MapController mapController,
  }) async {
    final value = await showMapCoordinateSearchSheet(context);
    if (!context.mounted || value == null || value.isEmpty) return;

    final resolvingLink = GoogleMapsLinkParser.looksLikeGoogleMapsLink(value);
    if (resolvingLink) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Resolvendo link do Google Maps…'),
          duration: Duration(seconds: 2),
        ),
      );
    }

    final parsed = await CoordinateParser.parseAsync(value);
    if (!context.mounted) return;
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não deu para achar esse ponto. Cole a coordenada ou o link do Google Maps.',
          ),
        ),
      );
      return;
    }

    prepareExplicitGoToLocalCamera(ref: ref, mapController: mapController);
    unawaited(MapCameraEase.move(mapController, to: parsed, zoom: 17.0));
    ref.read(destinationCoordinateMarkerProvider.notifier).state = parsed;
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Destino marcado no mapa'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  static Future<void> openMunicipalitySearch({
    required BuildContext context,
    required WidgetRef ref,
    required MapController mapController,
  }) async {
    await showMapMunicipalitySearch(
      context,
      onSelected: (LatLng point, String label) {
        if (!context.mounted) return;
        prepareExplicitGoToLocalCamera(ref: ref, mapController: mapController);
        unawaited(MapCameraEase.move(mapController, to: point, zoom: 13.0));
        ref.read(destinationCoordinateMarkerProvider.notifier).state = point;
        HapticFeedback.lightImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Destino: $label'),
            duration: const Duration(seconds: 3),
          ),
        );
      },
    );
  }
}
