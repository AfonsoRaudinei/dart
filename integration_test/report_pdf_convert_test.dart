import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:soloforte_app/core/html_templates/html_report_viewer.dart';

/// Precisa de simulador ou aparelho iOS: a conversão roda no WebKit nativo.
///
/// `flutter test integration_test/report_pdf_convert_test.dart -d <id>`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('HTML do relatório vira PDF sem fechar o app', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();

    final bytes = await convertReportHtmlToPdf(
      '<!DOCTYPE html><html><body><h1>Relatório</h1></body></html>',
    ).timeout(const Duration(seconds: 60));

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
