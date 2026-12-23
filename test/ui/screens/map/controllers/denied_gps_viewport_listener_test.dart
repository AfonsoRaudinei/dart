import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/ui/screens/map/controllers/map_viewport_controller.dart';

void main() {
  late String hostsSource;
  late String viewportSource;

  setUpAll(() {
    hostsSource = File(
      'lib/ui/screens/map/widgets/map_performance_hosts.dart',
    ).readAsStringSync();
    viewportSource = File(
      'lib/ui/screens/map/controllers/map_viewport_controller.dart',
    ).readAsStringSync();
  });

  test('listener reavalia fields e desenhos mesmo após aborto no default', () {
    expect(hostsSource, contains('drawingFeaturesProvider'));
    expect(hostsSource, contains('shouldReapplyInitialViewport'));
    expect(hostsSource, contains('_reapplyInitialViewportIfNeeded'));
    final fieldsListen = hostsSource.indexOf('ref.listen(mapFieldsProvider');
    final drawingsListen = hostsSource.indexOf(
      'ref.listen(drawingFeaturesProvider',
    );
    expect(fieldsListen, greaterThanOrEqualTo(0));
    expect(drawingsListen, greaterThan(fieldsListen));
    final fieldsBlock = hostsSource.substring(fieldsListen, drawingsListen);
    expect(fieldsBlock, contains('_reapplyInitialViewportIfNeeded'));
    expect(fieldsBlock.contains('InitialViewportState.aborted'), isFalse);
  });

  test('consultor sem GPS espera fields em vez de abortar cedo', () {
    expect(viewportSource, contains('locationBlocksGpsFix'));
    expect(viewportSource, contains('mapFieldsProvider.future'));
    expect(viewportSource, contains('_applyDeniedGpsViewport'));
    expect(viewportSource, contains('loadFeatures()'));
    expect(viewportSource, contains('shouldRecoverAbortedInitialViewport'));
  });

  test('dados tardios no default de São Paulo ainda reaplicam', () {
    expect(
      shouldReapplyInitialViewport(
        viewport: InitialViewportState.waitingForData,
        mapReady: true,
        cameraStillAtDefault: true,
        explicitCameraIntent: false,
        restoredThisBoot: false,
      ),
      isTrue,
    );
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
  });
}
