import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:soloforte_app/core/html_templates/report_html_to_pdf.dart';

const _html = '''
<html><head></head><body><p>Relatório</p></body></html>
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ReportHtmlPdfChannel.channel, null);
  });

  test('ReportHtmlPdfChannel retorna %PDF do canal nativo', () async {
    const pdfHeader = [0x25, 0x50, 0x44, 0x46];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ReportHtmlPdfChannel.channel, (call) async {
      expect(call.method, 'convertHtml');
      expect(call.arguments, isA<Map>());
      final args = call.arguments! as Map;
      expect(args['html'], '<html></html>');
      expect(args['width'], PdfPageFormat.a4.width);
      return Uint8List.fromList(pdfHeader);
    });

    final bytes = await const ReportHtmlPdfChannel().convertHtml(
      '<html></html>',
      format: PdfPageFormat.a4,
    );

    expect(bytes.sublist(0, 4), pdfHeader);
  });

  test('convertReportHtmlToPdf injeta CSS de impressão no iOS', () async {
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