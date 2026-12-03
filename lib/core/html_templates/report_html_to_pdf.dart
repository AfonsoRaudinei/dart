import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'report_pdf_html_prepare.dart';

/// Converte HTML editorial em bytes de PDF.
///
/// No iOS o plugin `printing` usa `UIApplicationDelegate.window`, que fica nulo
/// com UIScene (`FlutterSceneDelegate`). Usamos canal nativo com `WKWebView`
/// ancorado na janela ativa. Android e demais usam fallback via plugin printing.
///
/// Aplica [prepareReportHtmlForPdf] antes da rasterização (recomprime fotos,
/// CSS de impressão, teto de bytes).
Future<Uint8List> convertReportHtmlToPdf(String html) async {
  final prepared = await prepareReportHtmlForPdf(html);
  if (!kIsWeb && Platform.isIOS) {
    return const ReportHtmlPdfChannel().convertHtml(
      prepared,
      format: PdfPageFormat.a4,
    );
  }
  // ignore: deprecated_member_use
  return Printing.convertHtml(html: prepared, format: PdfPageFormat.a4);
}

@visibleForTesting
class ReportHtmlPdfChannel {
  const ReportHtmlPdfChannel();

  static const channel = MethodChannel('soloforte/report_html_pdf');

  Future<Uint8List> convertHtml(
    String html, {
    required PdfPageFormat format,
  }) async {
    final result = await channel.invokeMethod<ByteData>('convertHtml', {
      'html': html,
      'width': format.width,
      'height': format.height,
      'marginLeft': format.marginLeft,
      'marginTop': format.marginTop,
      'marginRight': format.marginRight,
      'marginBottom': format.marginBottom,
    });
    if (result == null) {
      throw StateError('PDF nativo retornou vazio.');
    }
    final bytes = result.buffer.asUint8List();
    if (bytes.isEmpty) {
      throw StateError('PDF nativo retornou vazio.');
    }
    return bytes;
  }
}