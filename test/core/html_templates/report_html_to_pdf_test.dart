import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/html_templates/report_html_to_pdf.dart';

const _html = '''
<html><head></head><body><p>Relatório</p></body></html>
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          ReportHtmlPdfChannel.channel,
          null,
        );
  });

  test('convertReportHtmlForPdf injeta CSS de impressão no iOS', () async {
    if (!Platform.isIOS) return;

    String? sentHtml;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ReportHtmlPdfChannel.channel, (
      call,
    ) async {
      expect(call.method, 'convertHtml');
      sentHtml = call.arguments['html'] as String?;
      return Uint8List.fromList('%PDF'.codeUnits);
    });

    await convertReportHtmlToPdf(_html);
    expect(sentHtml, contains('id="sf-pdf-print"'));
    expect(sentHtml, contains('@page'));
  });
}