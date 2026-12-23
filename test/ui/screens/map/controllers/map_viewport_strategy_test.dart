import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/agronomic_models.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/field_providers.dart';
import 'package:soloforte_app/modules/dashboard/domain/location_state.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/ui/components/map/widgets/producer_map_context_card.dart';
import 'package:soloforte_app/ui/screens/map/controllers/map_viewport_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('sem usuário o viewport segue GPS', () {
    expect(viewportUsesProducerStrategy(null), isFalse);
  });

  test('produtor encaixa nos talhões', () {
    final user = User.fromJson(const {
      'id': 'produtor-1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{'role': 'produtor'},
      'aud': 'authenticated',
      'created_at': '2026-08-16T12:00:00.000Z',
    })!;

    expect(viewportUsesProducerStrategy(user), isTrue);
  });

  test('consultor segue GPS', () {
    final user = User.fromJson(const {
      'id': 'consultor-1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{'role': 'consultor'},
      'aud': 'authenticated',
      'created_at': '2026-08-16T12:00:00.000Z',
    })!;

    expect(viewportUsesProducerStrategy(user), isFalse);
  });

  test('produtor com polígono salvo abre na fazenda', () {
    expect(
      resolveOfflineCamera(
        isProducer: true,
        hasStoredFarmPoints: true,
        fieldsLoading: false,
        gpsFixAvailable: false,
      ),
      OfflineCameraChoice.storedFarm,
    );
  });

  test('produtor aguarda dashboard antes de preferir GPS', () {
    expect(
      resolveOfflineCamera(
        isProducer: true,
        hasStoredFarmPoints: false,
        fieldsLoading: false,
        gpsFixAvailable: true,
        producerPropertyLoading: true,
      ),
      OfflineCameraChoice.wait,
    );
  });

  testWidgets('syncProducerMapFarmSelection define primeira fazenda', (
    tester,
  ) async {
    late WidgetRef widgetRef;
    const farms = [
      ProducerOwnFarm(
        id: 'farm-1',
        name: 'Fazenda 1',
        city: '',
        state: '',
        areaHa: 10,
        fields: [],
      ),
      ProducerOwnFarm(
        id: 'farm-2',
        name: 'Fazenda 2',
        city: '',
        state: '',
        areaHa: 20,
        fields: [],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            widgetRef = ref;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    syncProducerMapFarmSelection(widgetRef, farms, null);
    expect(widgetRef.read(producerMapSelectedFarmIdProvider), 'farm-1');
    expect(widgetRef.read(selectedFarmIdProvider), 'farm-1');
    expect(widgetRef.read(producerMapSelectedFieldIdProvider), isNull);
  });

  testWidgets('fazenda do consultor já seleciona o primeiro talhão', (
    tester,
  ) async {
    late WidgetRef widgetRef;
    const farms = [
      ProducerOwnFarm(
        id: 'farm-tv',
        name: 'Terra Viva',
        city: 'Pium',
        state: 'TO',
        areaHa: 200,
        sharedByConsultant: true,
        sourceClientId: 'client-jonathan',
        fields: [
          ProducerOwnField(
            id: 'talhao-1',
            name: 'Talhão 1',
            areaHa: 94.8,
            hasGeometry: true,
          ),
        ],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            widgetRef = ref;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    syncProducerMapFarmSelection(widgetRef, farms, null);
    expect(widgetRef.read(producerMapSelectedFarmIdProvider), 'farm-tv');
    expect(widgetRef.read(producerMapSelectedFieldIdProvider), 'talhao-1');
    expect(widgetRef.read(selectedTalhaoIdProvider), 'talhao-1');
  });

  test('sem GPS a coordenada da fazenda salva ainda vale', () {
    expect(
      resolveOfflineCamera(
        isProducer: false,
        hasStoredFarmPoints: true,
        fieldsLoading: false,
        gpsFixAvailable: false,
      ),
      OfflineCameraChoice.storedFarm,
    );
  });

  test('consultor com GPS não substitui o fix pela fazenda', () {
    expect(
      resolveOfflineCamera(
        isProducer: false,
        hasStoredFarmPoints: true,
        fieldsLoading: false,
        gpsFixAvailable: true,
      ),
      OfflineCameraChoice.gps,
    );
  });

  test('sem polígono próprio a câmera usa o talhão do consultor', () {
    const own = <LatLng>[];
    const linked = [LatLng(-10.0, -48.0)];

    expect(producerCameraPoints(ownPoints: own, linkedPoints: linked), linked);
  });

  test('polígono próprio tem prioridade sobre o do consultor', () {
    const own = [LatLng(-15.0, -48.0)];
    const linked = [LatLng(-10.0, -48.0)];

    expect(producerCameraPoints(ownPoints: own, linkedPoints: linked), own);
  });

  test('polígono local vira pontos da câmera', () {
    final fields = [
      Talhao(
        id: 'talhao-1',
        name: 'Talhão 1',
        areaHa: 10,
        crop: '',
        harvest: '',
        geometry: {
          'type': 'Polygon',
          'coordinates': [
            [
              [-48.0, -15.0],
              [-48.1, -15.0],
              [-48.1, -15.1],
              [-48.0, -15.0],
            ],
          ],
        },
      ),
    ];

    final points = polygonPointsFromFields(fields);
    expect(points, isNotEmpty);
    expect(points.first, const LatLng(-15.0, -48.0));
  });

  test('MultiPolygon agrega pontos de bbox', () {
    final fields = [
      Talhao(
        id: 'talhao-mp',
        name: 'MP',
        areaHa: 10,
        crop: '',
        harvest: '',
        geometry: {
          'type': 'MultiPolygon',
          'coordinates': [
            [
              [
                [-48.0, -15.0],
                [-48.1, -15.0],
                [-48.1, -15.1],
                [-48.0, -15.0],
              ],
            ],
            [
              [
                [-47.9, -15.0],
                [-47.8, -15.0],
                [-47.8, -15.1],
                [-47.9, -15.0],
              ],
            ],
          ],
        },
      ),
    ];

    final points = polygonPointsFromFields(fields);
    expect(points.length, greaterThan(4));
    expect(points.any((p) => p.longitude <= -47.9), isTrue);
  });

  test('GPS tardio não move se o talhão já enquadrou', () {
    expect(
      shouldCommitGpsMove(
        viewport: InitialViewportState.applied,
        explicitCameraIntent: false,
      ),
      isFalse,
    );
  });

  test('GPS tardio não move com intent explícito mesmo em idle', () {
    expect(
      shouldCommitGpsMove(
        viewport: InitialViewportState.idle,
        explicitCameraIntent: true,
      ),
      isFalse,
    );
  });

  test('GPS inicial move quando idle e sem intent', () {
    expect(
      shouldCommitGpsMove(
        viewport: InitialViewportState.idle,
        explicitCameraIntent: false,
      ),
      isTrue,
    );
  });

  test('aborted também bloqueia o move GPS', () {
    expect(
      shouldCommitGpsMove(
        viewport: InitialViewportState.aborted,
        explicitCameraIntent: false,
      ),
      isFalse,
    );
  });

  test('GPS bloqueado ou serviço desligado impede o fix', () {
    expect(locationBlocksGpsFix(LocationState.permissionDenied), isTrue);
    expect(locationBlocksGpsFix(LocationState.serviceDisabled), isTrue);
    expect(locationBlocksGpsFix(LocationState.available), isFalse);
    expect(locationBlocksGpsFix(LocationState.checking), isFalse);
  });

  test('consultor sem GPS e fields ainda loading espera', () {
    expect(
      resolveDeniedGpsCamera(
        hasFarmPoints: false,
        fieldsLoading: true,
        hasDrawingPoints: false,
        drawingsSettled: false,
      ),
      DeniedGpsCameraChoice.wait,
    );
  });

  test('fields com polígono enquadram a fazenda sem GPS', () {
    expect(
      resolveDeniedGpsCamera(
        hasFarmPoints: true,
        fieldsLoading: false,
        hasDrawingPoints: false,
        drawingsSettled: false,
      ),
      DeniedGpsCameraChoice.farm,
    );
  });

  test('fields vazios com desenho usam os pontos do desenho', () {
    expect(
      resolveDeniedGpsCamera(
        hasFarmPoints: false,
        fieldsLoading: false,
        hasDrawingPoints: true,
        drawingsSettled: true,
      ),
      DeniedGpsCameraChoice.drawings,
    );
  });

  test('sem ponto e desenhos ainda não assentados espera', () {
    expect(
      resolveDeniedGpsCamera(
        hasFarmPoints: false,
        fieldsLoading: false,
        hasDrawingPoints: false,
        drawingsSettled: false,
      ),
      DeniedGpsCameraChoice.wait,
    );
  });

  test('fields e desenhos assentados vazios abortam', () {
    expect(
      resolveDeniedGpsCamera(
        hasFarmPoints: false,
        fieldsLoading: false,
        hasDrawingPoints: false,
        drawingsSettled: true,
      ),
      DeniedGpsCameraChoice.abort,
    );
  });

  test('desenho ativo vira pontos da câmera', () {
    final now = DateTime(2026);
    final feature = DrawingFeature(
      id: 'desenho-to',
      geometry: DrawingPolygon(
        coordinates: [
          [
            [-48.88, -10.17],
            [-48.87, -10.17],
            [-48.87, -10.18],
            [-48.88, -10.17],
          ],
        ],
      ),
      properties: DrawingProperties(
        nome: 'Talhão TO',
        tipo: DrawingType.talhao,
        origem: DrawingOrigin.desenho_manual,
        status: DrawingStatus.rascunho,
        autorId: 'consultor-1',
        autorTipo: AuthorType.consultor,
        areaHa: 10,
        versao: 1,
        ativo: true,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final points = polygonPointsFromDrawings([feature]);
    expect(points, isNotEmpty);
    expect(points.first, const LatLng(-10.17, -48.88));
  });

  test(
    'listener recupera aborto no default quando fields ou desenhos chegam',
    () {
      expect(
        shouldReapplyInitialViewport(
          viewport: InitialViewportState.aborted,
          mapReady: true,
          cameraStillAtDefault: true,
          explicitCameraIntent: false,
          restoredThisBoot: false,
        ),
        isTrue,
      );
      expect(
        shouldRecoverAbortedInitialViewport(
          viewport: InitialViewportState.aborted,
          cameraStillAtDefault: true,
          explicitCameraIntent: false,
          restoredThisBoot: false,
        ),
        isTrue,
      );
    },
  );

  test('listener não reaplica aborto se o usuário já moveu o mapa', () {
    expect(
      shouldReapplyInitialViewport(
        viewport: InitialViewportState.aborted,
        mapReady: true,
        cameraStillAtDefault: false,
        explicitCameraIntent: false,
        restoredThisBoot: false,
      ),
      isFalse,
    );
  });

  test('listener não reaplica aborto com intent explícito ou restore', () {
    expect(
      shouldReapplyInitialViewport(
        viewport: InitialViewportState.aborted,
        mapReady: true,
        cameraStillAtDefault: true,
        explicitCameraIntent: true,
        restoredThisBoot: false,
      ),
      isFalse,
    );
    expect(
      shouldReapplyInitialViewport(
        viewport: InitialViewportState.aborted,
        mapReady: true,
        cameraStillAtDefault: true,
        explicitCameraIntent: false,
        restoredThisBoot: true,
      ),
      isFalse,
    );
  });

  test('pan em waitingForData não reaplica o viewport', () {
    expect(
      shouldReapplyInitialViewport(
        viewport: InitialViewportState.waitingForData,
        mapReady: true,
        cameraStillAtDefault: false,
        explicitCameraIntent: false,
        restoredThisBoot: false,
      ),
      isFalse,
    );
  });

  test('notify de desenho vazio não reaplica', () {
    expect(
      shouldReapplyOnDrawingFeaturesChange(
        previousHadPolygonPoints: false,
        nextHadPolygonPoints: false,
      ),
      isFalse,
    );
    expect(
      shouldReapplyOnDrawingFeaturesChange(
        previousHadPolygonPoints: false,
        nextHadPolygonPoints: true,
      ),
      isTrue,
    );
  });
}
