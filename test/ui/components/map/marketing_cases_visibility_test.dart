import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/core/state/map_state.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_case_marker.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_sem_metal_pin.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';
import 'package:soloforte_app/ui/components/map/widgets/isolated_marker_layers.dart';

class _HiddenMarketingCases extends ShowMarketingCases {
  @override
  bool build() => false;
}

class _VisibleMarketingCases extends ShowMarketingCases {
  @override
  bool build() => true;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    final tempDir = await Directory.systemTemp.createTemp(
      'marketing_cases_visibility_',
    );
    PathProviderPlatform.instance = _DocsPathProvider(tempDir.path);
    try {
      Supabase.instance;
    } catch (_) {
      await Supabase.initialize(
        url: 'https://mock-supabase-for-tests.co',
        anonKey: 'mock-anon-key-1234567890abcdef',
      );
    }
    // DrawingController() dispara loadFeatures no construtor.
    await DatabaseHelper.instance.database;
  });

  testWidgets(
    'IsolatedMarketingMarkersLayer não monta marker quando cases estão ocultos',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            showMarketingCasesProvider.overrideWith(_HiddenMarketingCases.new),
            drawingControllerProvider.overrideWith(
              (ref) => DrawingController(),
            ),
          ],
          child: const MaterialApp(home: IsolatedMarketingMarkersLayer()),
        ),
      );

      await tester.pump();

      expect(find.byType(MarkerLayer), findsNothing);
      expect(find.byType(MarketingCaseMarker), findsNothing);
    },
  );

  testWidgets(
    'IsolatedMarketingMarkersLayer não monta marker com overlay NDVI ativo',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            showMarketingCasesProvider.overrideWith(_VisibleMarketingCases.new),
            mapNdviOverlayFieldIdProvider.overrideWith((ref) => 'field-1'),
            drawingControllerProvider.overrideWith(
              (ref) => DrawingController(),
            ),
          ],
          child: const MaterialApp(home: IsolatedMarketingMarkersLayer()),
        ),
      );

      await tester.pump();

      expect(find.byType(MarkerLayer), findsNothing);
      expect(find.byType(MarketingCaseMarker), findsNothing);
    },
  );

  testWidgets(
    'IsolatedMarketingMarkersLayer não monta marker enquanto o desenho ocupa o mapa',
    (tester) async {
      final drawing = DrawingController()..selectTool('polygon');
      expect(drawing.suppressesMapContextTaps, isTrue);

      final container = ProviderContainer(
        overrides: [
          showMarketingCasesProvider.overrideWith(_VisibleMarketingCases.new),
          drawingControllerProvider.overrideWith((ref) => drawing),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: IsolatedMarketingMarkersLayer()),
        ),
      );

      await tester.pump();

      expect(find.byType(MarkerLayer), findsNothing);
      expect(find.byType(MarketingCaseMarker), findsNothing);
      expect(container.read(showMarketingCasesProvider), isTrue);
    },
  );

  testWidgets(
    'autor vê o troféu do case sem metal abaixo do zoom do bronze',
    (tester) async {
      LocalSessionIdentity.resetForTesting();
      LocalSessionIdentity.remember('author-1');
      addTearDown(LocalSessionIdentity.resetForTesting);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            showMarketingCasesProvider.overrideWith(_VisibleMarketingCases.new),
            drawingControllerProvider.overrideWith(
              (ref) => DrawingController(),
            ),
            currentUserRoleProvider.overrideWithValue(UserRole.consultor),
            publishedCasesProvider.overrideWith(
              (ref) => [_publishedCase(ownerUserId: 'author-1')],
            ),
            mapCameraSnapshotProvider.overrideWith(
              (ref) => MapCameraSnapshot(
                center: const LatLng(-10, -48),
                zoom: 10,
                visibleBounds: LatLngBounds(
                  const LatLng(-11, -49),
                  const LatLng(-9, -47),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(-10, -48),
                initialZoom: 10,
              ),
              children: [IsolatedMarketingMarkersLayer()],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MarketingSemMetalPin), findsOneWidget);
      expect(
        tester.widget<MarketingSemMetalPin>(find.byType(MarketingSemMetalPin)).tipo,
        CaseTipo.resultado,
      );
      expect(find.byType(MarketingCaseMarker), findsNothing);
    },
  );

  testWidgets(
    'autor vê o megafone vermelho no case de avaliação sem metal',
    (tester) async {
      LocalSessionIdentity.resetForTesting();
      LocalSessionIdentity.remember('author-1');
      addTearDown(LocalSessionIdentity.resetForTesting);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            showMarketingCasesProvider.overrideWith(_VisibleMarketingCases.new),
            drawingControllerProvider.overrideWith(
              (ref) => DrawingController(),
            ),
            currentUserRoleProvider.overrideWithValue(UserRole.consultor),
            publishedCasesProvider.overrideWith(
              (ref) => [
                _publishedCase(
                  ownerUserId: 'author-1',
                  tipo: CaseTipo.avaliacao,
                ),
              ],
            ),
            mapCameraSnapshotProvider.overrideWith(
              (ref) => MapCameraSnapshot(
                center: const LatLng(-10, -48),
                zoom: 10,
                visibleBounds: LatLngBounds(
                  const LatLng(-11, -49),
                  const LatLng(-9, -47),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(-10, -48),
                initialZoom: 10,
              ),
              children: [IsolatedMarketingMarkersLayer()],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(MarketingSemMetalPin), findsOneWidget);
      expect(
        tester.widget<MarketingSemMetalPin>(find.byType(MarketingSemMetalPin)).tipo,
        CaseTipo.avaliacao,
      );
      expect(find.byType(MarketingCaseMarker), findsNothing);
    },
  );

  testWidgets('case Bronze com metal continua oculto abaixo do zoom 14', (
    tester,
  ) async {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember('author-1');
    addTearDown(LocalSessionIdentity.resetForTesting);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          showMarketingCasesProvider.overrideWith(_VisibleMarketingCases.new),
          drawingControllerProvider.overrideWith((ref) => DrawingController()),
          currentUserRoleProvider.overrideWithValue(UserRole.consultor),
          publishedCasesProvider.overrideWith(
            (ref) => [
              _publishedCase(
                ownerUserId: 'author-1',
                visibilidade: PlanoMarketing.bronze,
                liberadoEm: DateTime.utc(2026, 6, 1),
                publicoAte: DateTime.utc(2026, 8, 1),
              ),
            ],
          ),
          mapCameraSnapshotProvider.overrideWith(
            (ref) => MapCameraSnapshot(
              center: const LatLng(-10, -48),
              zoom: 10,
              visibleBounds: LatLngBounds(
                const LatLng(-11, -49),
                const LatLng(-9, -47),
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: FlutterMap(
            options: MapOptions(
              initialCenter: LatLng(-10, -48),
              initialZoom: 10,
            ),
            children: [IsolatedMarketingMarkersLayer()],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(MarketingSemMetalPin), findsNothing);
    expect(find.byType(MarketingCaseMarker), findsNothing);
  });

  testWidgets('case sem metal de outro autor não aparece no mapa privado', (
    tester,
  ) async {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember('author-1');
    addTearDown(LocalSessionIdentity.resetForTesting);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          showMarketingCasesProvider.overrideWith(_VisibleMarketingCases.new),
          drawingControllerProvider.overrideWith((ref) => DrawingController()),
          currentUserRoleProvider.overrideWithValue(UserRole.consultor),
          publishedCasesProvider.overrideWith(
            (ref) => [_publishedCase(ownerUserId: 'outro')],
          ),
        ],
        child: const MaterialApp(
          home: FlutterMap(
            options: MapOptions(
              initialCenter: LatLng(-10, -48),
              initialZoom: 16,
            ),
            children: [IsolatedMarketingMarkersLayer()],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(MarketingSemMetalPin), findsNothing);
    expect(find.byType(MarketingCaseMarker), findsNothing);
  });

}

MarketingCase _publishedCase({
  required String ownerUserId,
  CaseTipo tipo = CaseTipo.resultado,
  PlanoMarketing visibilidade = PlanoMarketing.bronze,
  DateTime? liberadoEm,
  DateTime? publicoAte,
}) {
  final now = DateTime.utc(2026, 6, 1);
  return MarketingCase(
    id: 'case-sem-metal',
    tipo: tipo,
    visibilidade: visibilidade,
    lat: -10,
    lng: -48,
    localizacaoTexto: 'Local',
    produtorFazenda: 'Fazenda',
    produtoUtilizado: 'Produto',
    ownerUserId: ownerUserId,
    liberadoEm: liberadoEm,
    publicoAte: publicoAte,
    criadoEm: now,
    atualizadoEm: now,
  );
}

class _DocsPathProvider extends PathProviderPlatform {
  _DocsPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
