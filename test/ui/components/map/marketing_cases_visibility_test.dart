import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:soloforte_app/core/database/database_helper.dart';
import 'package:soloforte_app/core/state/map_ndvi_overlay.dart';
import 'package:soloforte_app/core/state/map_state.dart';
import 'package:soloforte_app/modules/drawing/presentation/providers/drawing_provider.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_case_marker.dart';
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
}

class _DocsPathProvider extends PathProviderPlatform {
  _DocsPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}
