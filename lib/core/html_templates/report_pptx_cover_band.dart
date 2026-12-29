import 'dart:convert';

import 'package:image/image.dart' as img;

import '../utils/app_logger.dart';
import 'report_pptx_shell_packer.dart';

/// Faixa do topo e selo do logo lidos do HTML do relatório, para a capa do
/// PPT sair igual ao PDF.
class ReportPptxCoverBand {
  const ReportPptxCoverBand({required this.band, this.logo});

  /// `.sf-banner-img`: arte do emissor ou faixa laranja padrão.
  final ReportPptxShellImage band;

  /// `.sf-banner-logo`: logo no selo branco. Nulo com o selo desligado.
  final ReportPptxShellImage? logo;

  /// `null` quando o HTML não traz a faixa (ou ela está corrompida).
  static ReportPptxCoverBand? fromHtml(String html) {
    final band = _dataUriImage(html, 'sf-banner-img');
    if (band == null) return null;
    return ReportPptxCoverBand(
      band: band,
      logo: _dataUriImage(html, 'sf-banner-logo'),
    );
  }

  /// Primeira `<img class="[cssClass]" src="data:image/...">`, com as
  /// dimensões reais da imagem.
  static ReportPptxShellImage? _dataUriImage(String html, String cssClass) {
    final match = RegExp(
      '<img\\b[^>]*class="(?:[^"]*\\s)?$cssClass(?:\\s[^"]*)?"[^>]*'
      'src="data:image/(png|jpe?g);base64,([^"]+)"',
      caseSensitive: false,
    ).firstMatch(html);
    if (match == null) return null;
    try {
      final bytes = base64Decode(match.group(2)!);
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      return ReportPptxShellImage(
        bytes: bytes,
        ext: match.group(1)!.toLowerCase() == 'png' ? 'png' : 'jpeg',
        width: decoded.width,
        height: decoded.height,
      );
    } catch (e) {
      AppLogger.warning(
        'PPTX: imagem da faixa ($cssClass) ignorada',
        tag: 'ReportPptxCoverBand',
        error: e,
      );
      return null;
    }
  }
}
