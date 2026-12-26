import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Teto da cópia HTML enviada ao WebKit de impressão (~8 MB, em **bytes**).
@visibleForTesting
const int kReportPdfHtmlMaxBytes = 8 * 1024 * 1024;

@visibleForTesting
const int kReportPdfImageMaxDimension = 1440;

@visibleForTesting
const int kReportPdfJpegQuality = 82;

/// Data URIs menores que isto são recomprimidas inline (sem custo de isolate).
const int _inlineRecompressMaxChars = 64 * 1024;

/// Margens alinhadas a [PdfPageFormat.a4] (pacote `pdf`, 40 pt).
@visibleForTesting
const String kReportPdfPageMarginCss = '40pt';

const _printStyle =
    '''
<style id="sf-pdf-print">
@page { size: A4; margin: $kReportPdfPageMarginCss; }
html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
/* A sombra translúcida sob as divisórias sai como barra preta no PDF do
   iOS (o alfa se perde): branco opaco no lugar. */
:root { --sf-band-shade: linear-gradient(#FFFFFF, #FFFFFF); }
audio,
#sf-share-pdf-toolbar,
.sf-share-pdf-stub { display: none !important; }
@media print {
  html, body, .sf-doc { overflow: visible; }
  audio,
  #sf-share-pdf-toolbar,
  .sf-share-pdf-stub { display: none !important; }
  .sf-figure,
  .sf-figure > label,
  .sf-figure img,
  img[data-sf-photo] {
    break-inside: avoid;
    page-break-inside: avoid;
  }
  .sf-figure-grid {
    display: block;
    font-size: 0;
    line-height: 0;
  }
  .sf-figure-grid .sf-figure {
    display: inline-table;
    width: 48%;
    margin: 0 1% 10px 0;
    font-size: 11pt;
    line-height: 1.4;
    vertical-align: top;
    break-inside: avoid;
    page-break-inside: avoid;
  }
  .sf-figure-grid:not(.mk-compare) .sf-figure:last-child:nth-of-type(odd) {
    width: 100%;
    margin-right: 0;
  }
  .mk-compare.uma-foto .sf-figure,
  .sf-figure[style*="grid-column: 1 / -1"] {
    width: 100%;
    margin-right: 0;
  }
  .sf-figure img,
  img[data-sf-photo] {
    max-width: 100%;
    max-height: 220mm;
  }
  .sf-figure-hero > label { text-align: center; }
  .sf-figure-hero img {
    width: auto;
    height: auto;
    max-width: 100%;
    max-height: 220mm;
    margin-inline: auto;
  }
}
</style>
''';

/// Cópia leve do HTML para [Printing.convertHtml].
///
/// - remove o áudio embutido (base64) e esconde o player; a legenda
///   (duração, ficha) permanece;
/// - recomprime imagens `data:image/*` (máx. [kReportPdfImageMaxDimension]);
/// - esconde o rodapé de `window.print()`; a grade vira inline-table e a
///   foto tem teto de 220mm para não ser cortada na divisa;
/// - se passar de [kReportPdfHtmlMaxBytes] bytes, descarta fotos do fim e,
///   em último caso, corta o documento.
///
/// O HTML exibido no app não muda.
Future<String> prepareReportHtmlForPdf(String html) async {
  var prepared = _stripAudioFromHtml(html);
  prepared = await _recompressDataUriImages(
    prepared,
    maxDimension: kReportPdfImageMaxDimension,
    jpegQuality: kReportPdfJpegQuality,
  );
  prepared = _injectPrintStyle(prepared);
  prepared = trimReportHtmlToMaxBytes(prepared, kReportPdfHtmlMaxBytes);
  return prepared;
}

String _injectPrintStyle(String html) {
  if (html.contains('id="sf-pdf-print"')) return html;
  if (html.contains('</head>')) {
    return html.replaceFirst('</head>', '$_printStyle</head>');
  }
  return '$_printStyle$html';
}

/// Remove só o payload base64 do áudio (o peso); o elemento fica, escondido
/// pelo CSS de impressão, para não mexer na estrutura/legenda do documento.
String _stripAudioFromHtml(String html) {
  return html
      .replaceAll(
        RegExp(r'\bsrc="data:audio/[^"]*"', caseSensitive: false),
        'src=""',
      )
      .replaceAll(
        RegExp(r"\bsrc='data:audio/[^']*'", caseSensitive: false),
        "src=''",
      );
}

final _imgDataUriPattern = RegExp(
  r'(<img\b[^>]*\bsrc=")(data:image/[^";]+(?:;base64,[^"]+)?)(")',
  caseSensitive: false,
);

Future<String> _recompressDataUriImages(
  String html, {
  required int maxDimension,
  required int jpegQuality,
}) async {
  final matches = _imgDataUriPattern.allMatches(html).toList();
  if (matches.isEmpty) return html;

  var result = html;
  for (final match in matches.reversed) {
    final uri = match.group(2)!;
    final request = _RecompressRequest(
      dataUri: uri,
      maxDimension: maxDimension,
      jpegQuality: jpegQuality,
    );
    final lighter = uri.length < _inlineRecompressMaxChars
        ? _recompressDataUriIsolate(request)
        : await compute(_recompressDataUriIsolate, request);
    if (lighter == null || lighter == uri) continue;
    result = result.replaceRange(
      match.start,
      match.end,
      '${match.group(1)}$lighter${match.group(3)}',
    );
  }
  return result;
}

class _RecompressRequest {
  const _RecompressRequest({
    required this.dataUri,
    required this.maxDimension,
    required this.jpegQuality,
  });

  final String dataUri;
  final int maxDimension;
  final int jpegQuality;
}

String? _recompressDataUriIsolate(_RecompressRequest request) {
  try {
    final bytes = UriData.parse(request.dataUri).contentAsBytes();
    if (bytes.isEmpty) return null;
    final rawDecoded = img.decodeImage(bytes);
    if (rawDecoded == null) return null;
    final decoded = img.bakeOrientation(rawDecoded);

    final shouldResize =
        decoded.width > request.maxDimension ||
        decoded.height > request.maxDimension;
    // Já dentro do teto (o HTML já comprimiu): não recodifica de novo em
    // JPEG — evita um segundo passo com perda sobre uma foto já comprimida.
    if (!shouldResize) return null;
    final output = img.copyResize(
      decoded,
      width: decoded.width >= decoded.height ? request.maxDimension : null,
      height: decoded.height > decoded.width ? request.maxDimension : null,
      interpolation: img.Interpolation.average,
    );

    final jpg = Uint8List.fromList(
      img.encodeJpg(output, quality: request.jpegQuality),
    );
    if (jpg.length >= bytes.length) return null;
    return 'data:image/jpeg;base64,${base64Encode(jpg)}';
  } catch (_) {
    return null;
  }
}

final _photoImgPattern = RegExp(
  r'<img\b[^>]*\bdata-sf-photo\b[^>]*>',
  caseSensitive: false,
);

const _closingTags = '</body></html>';

/// Garante `utf8.encode(result).length <= maxBytes`.
///
/// 1. remove `<img data-sf-photo>` do fim para o começo;
/// 2. se ainda passar, corta o texto em fronteira de caractere UTF-8 (nunca
///    no meio de um code point/emoji), descarta uma tag aberta pela metade e
///    fecha com `</body></html>`.
@visibleForTesting
String trimReportHtmlToMaxBytes(String html, int maxBytes) {
  var bytes = utf8.encode(html).length;
  if (bytes <= maxBytes) return html;

  var trimmed = html;
  final matches = _photoImgPattern.allMatches(html).toList();
  for (var i = matches.length - 1; i >= 0 && bytes > maxBytes; i--) {
    final match = matches[i];
    bytes -= utf8.encode(match[0]!).length;
    trimmed = trimmed.replaceRange(match.start, match.end, '');
  }
  if (utf8.encode(trimmed).length <= maxBytes) return trimmed;
  return _cutToMaxBytes(trimmed, maxBytes);
}

String _cutToMaxBytes(String html, int maxBytes) {
  final closingLen = utf8.encode(_closingTags).length;
  final bytes = utf8.encode(html);
  if (maxBytes - closingLen <= 0) return '';

  var end = bytes.length.clamp(0, maxBytes - closingLen);
  while (end > 0) {
    var sliceEnd = end;
    while (sliceEnd > 0 && (bytes[sliceEnd] & 0xC0) == 0x80) {
      sliceEnd--;
    }
    var head = utf8.decode(bytes.sublist(0, sliceEnd));
    final lastOpen = head.lastIndexOf('<');
    if (lastOpen > head.lastIndexOf('>')) head = head.substring(0, lastOpen);
    head = _closeUnclosedStyleAndScript(head);
    final result = '$head$_closingTags';
    if (utf8.encode(result).length <= maxBytes) return result;
    end = sliceEnd - 1;
  }
  return '';
}

String _closeUnclosedStyleAndScript(String head) {
  final events = <_StyleScriptEvent>[];
  for (final match in RegExp(
    r'<(style|script)\b',
    caseSensitive: false,
  ).allMatches(head)) {
    events.add(
      _StyleScriptEvent(
        match.start,
        match.group(1)!.toLowerCase(),
        isOpen: true,
      ),
    );
  }
  for (final match in RegExp(
    r'</(style|script)\s*>',
    caseSensitive: false,
  ).allMatches(head)) {
    events.add(
      _StyleScriptEvent(
        match.start,
        match.group(1)!.toLowerCase(),
        isOpen: false,
      ),
    );
  }
  if (events.isEmpty) return head;
  events.sort((a, b) => a.offset.compareTo(b.offset));

  final openStack = <String>[];
  for (final event in events) {
    if (event.isOpen) {
      openStack.add(event.tag);
      continue;
    }
    if (openStack.isEmpty) continue;
    if (openStack.last == event.tag) {
      openStack.removeLast();
      continue;
    }
    openStack.remove(event.tag);
  }

  if (openStack.isEmpty) return head;
  final closers = StringBuffer();
  for (var i = openStack.length - 1; i >= 0; i--) {
    closers.write('</${openStack[i]}>');
  }
  return '$head$closers';
}

class _StyleScriptEvent {
  const _StyleScriptEvent(this.offset, this.tag, {required this.isOpen});

  final int offset;
  final String tag;
  final bool isOpen;
}
