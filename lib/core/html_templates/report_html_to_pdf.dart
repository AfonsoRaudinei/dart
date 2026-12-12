import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

/// Converte HTML editorial em bytes de PDF.
///
/// No iOS o plugin `printing` usa `UIApplicationDelegate.window`, que fica nulo
/// com UIScene (`FlutterSceneDelegate`). Usamos canal nativo com `WKWebView`
/// ancorado na janela ativa. Android e demais usam `Printing.convertHtml` (A4).
Future<Uint8List> convertReportHtmlToPdf(String html) async {
  if (!kIsWeb && Platform.isIOS) {
    return const ReportHtmlPdfChannel().convertHtml(
      html,
      format: PdfPageFormat.a4,
    );
  }
  // ignore: deprecated_member_use
  return Printing.convertHtml(html: html, format: PdfPageFormat.a4);
}

@visibleForTesting
class ReportHtmlPdfChannel {
  const ReportHtmlPdfChannel();

  static const channel = MethodChannel('soloforte/report_html_pdf');

  Future<Uint8List> convertHtml(
    String html, {
    required PdfPageFormat format,
  }) async {
    final bytes = await channel.invokeMethod<Uint8List>('convertHtml', {
      'html': html,
      'width': format.width,
      'height': format.height,
      'marginLeft': format.marginLeft,
      'marginTop': format.marginTop,
      'marginRight': format.marginRight,
      'marginBottom': format.marginBottom,
    });
    if (bytes == null || bytes.isEmpty) {
      throw StateError('PDF nativo retornou vazio.');
    }
    return bytes;
  }
}