import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/modules/map/presentation/providers/map_location_mode_provider.dart';
import 'package:soloforte_app/ui/screens/map/handlers/map_go_to_local_handler.dart';

void main() {
  testWidgets('prepareExplicitGoToLocalCamera reseta modo GPS e arma intenção', (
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
            options: const MapOptions(
              initialCenter: LatLng(-15.78, -47.93),
              initialZoom: 12,
            ),
            children: [
              Consumer(
                builder: (context, ref, _) {
                  widgetRef = ref;
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    widgetRef.read(mapLocationModeProvider.notifier).state =
        MapLocationMode.following;

    MapGoToLocalHandler.prepareExplicitGoToLocalCamera(
      ref: widgetRef,
      mapController: mapController,
    );

    expect(widgetRef.read(mapLocationModeProvider), MapLocationMode.idle);
    expect(widgetRef.read(explicitMapCameraIntentProvider).armed, isTrue);
    expect(
      widgetRef.read(viewportStateProvider),
      InitialViewportState.applied,
    );
  });
}