import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps until idle or [settleTimeout], then one layout frame for sheet motion.
///
/// Prefer over unbounded [WidgetTester.pumpAndSettle] when subtrees schedule
/// frames indefinitely (location stream, repeating animations).
Future<void> pumpSettleBounded(
  WidgetTester tester, {
  Duration frameStep = const Duration(milliseconds: 16),
  Duration settleTimeout = const Duration(milliseconds: 500),
  Duration motionPadding = const Duration(milliseconds: 320),
}) async {
  try {
    await tester.pumpAndSettle(
      frameStep,
      EnginePhase.sendSemanticsUpdate,
      settleTimeout,
    );
  } on FlutterError catch (error) {
    if (error.message != 'pumpAndSettle timed out') {
      rethrow;
    }
  }
  await tester.pump(motionPadding);
}

/// After [pumpWidget] when perpetual frames prevent settling.
Future<void> pumpUiFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}