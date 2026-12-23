import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/state/map_ui_providers.dart';
import 'package:soloforte_app/ui/screens/map/controllers/map_viewport_controller.dart';

void main() {
  setUp(MapViewportController.resetInitialViewportApplyGate);
  tearDown(MapViewportController.resetInitialViewportApplyGate);

  test('notify de desenho vazio não reaplica o viewport', () {
    expect(
      shouldReapplyOnDrawingFeaturesChange(
        previousHadPolygonPoints: false,
        nextHadPolygonPoints: false,
      ),
      isFalse,
    );
    expect(
      shouldReapplyOnDrawingFeaturesChange(
        previousHadPolygonPoints: true,
        nextHadPolygonPoints: true,
      ),
      isFalse,
    );
  });

  test('polígono que aparece no desenho reaplica o viewport', () {
    expect(
      shouldReapplyOnDrawingFeaturesChange(
        previousHadPolygonPoints: false,
        nextHadPolygonPoints: true,
      ),
      isTrue,
    );
  });

  test('fields só reaplicam ao sair de loading', () {
    expect(
      shouldReapplyOnFieldsChange(previousLoading: true, nextSettled: true),
      isTrue,
    );
    expect(
      shouldReapplyOnFieldsChange(previousLoading: false, nextSettled: true),
      isFalse,
    );
  });

  test('sem GPS, listen vazio com fields assentados aborta a espera', () {
    expect(
      shouldAbortAfterEmptyDrawingListen(
        gpsLocationBlocked: true,
        nextHadPolygonPoints: false,
        fieldsSettledEmpty: true,
        viewport: InitialViewportState.waitingForData,
        cameraStillAtDefault: true,
        explicitCameraIntent: false,
        restoredThisBoot: false,
      ),
      isTrue,
    );
  });

  test('com GPS disponível, listen vazio não aborta a espera', () {
    expect(
      shouldAbortAfterEmptyDrawingListen(
        gpsLocationBlocked: false,
        nextHadPolygonPoints: false,
        fieldsSettledEmpty: true,
        viewport: InitialViewportState.waitingForData,
        cameraStillAtDefault: true,
        explicitCameraIntent: false,
        restoredThisBoot: false,
      ),
      isFalse,
    );
  });

  test('listen seguinte ainda sem polígono não reabre apply abortado', () {
    expect(
      shouldAbortAfterEmptyDrawingListen(
        gpsLocationBlocked: true,
        nextHadPolygonPoints: false,
        fieldsSettledEmpty: true,
        viewport: InitialViewportState.aborted,
        cameraStillAtDefault: true,
        explicitCameraIntent: false,
        restoredThisBoot: false,
      ),
      isFalse,
    );
    expect(
      shouldReapplyOnDrawingFeaturesChange(
        previousHadPolygonPoints: false,
        nextHadPolygonPoints: false,
      ),
      isFalse,
    );
  });

  test('pan em waitingForData não reaplica', () {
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
    expect(
      shouldCommitAutomaticCameraMove(
        cameraStillAtDefault: false,
        explicitCameraIntent: false,
      ),
      isFalse,
    );
  });

  test('apply concorrente não dispara segundo voo', () {
    expect(MapViewportController.beginInitialViewportApply(), isTrue);
    expect(MapViewportController.beginInitialViewportApply(), isFalse);
    MapViewportController.endInitialViewportApply();
    expect(MapViewportController.beginInitialViewportApply(), isTrue);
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
  });
}
