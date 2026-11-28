import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/drawing/presentation/widgets/drawing_sync_quota_snackbar.dart';

void main() {
  testWidgets('snackbar de cota mostra Ver planos', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDrawingSyncQuotaLimitSnackBar(
                context,
                omittedCount: 2,
                onVerPlanos: () {},
              ),
              child: const Text('show'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show'));
    await tester.pump();

    expect(find.text('Ver planos'), findsOneWidget);
    expect(find.textContaining('2 talhões'), findsOneWidget);
  });
}