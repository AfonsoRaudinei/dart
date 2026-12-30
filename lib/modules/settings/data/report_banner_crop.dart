import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:soloforte_app/core/html_templates/report_header_band.dart';

/// Arte da faixa já cortada, com a largura útil da imagem original.
class ReportBannerCrop {
  const ReportBannerCrop({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.sourceCropWidth,
  });

  final Uint8List jpeg;
  final int width;
  final int height;

  /// Largura do recorte na imagem original (antes de reduzir). Abaixo de
  /// [ReportHeaderBand.minSharpWidth] a faixa perde nitidez.
  final int sourceCropWidth;
}

/// Parâmetros do corte, num só objeto para rodar em isolate via `compute`.
///
/// [aspectRatio]/[recommendedWidth] default para a faixa do topo; o rodapé
/// (proporção diferente) passa os seus.
class ReportBannerCropRequest {
  const ReportBannerCropRequest(
    this.bytes, {
    this.focusY = 0.5,
    this.aspectRatio = ReportHeaderBand.aspectRatio,
    this.recommendedWidth = ReportHeaderBand.recommendedWidth,
  });

  final Uint8List bytes;
  final double focusY;
  final double aspectRatio;
  final int recommendedWidth;
}

/// Corta a imagem na proporção pedida ([ReportBannerCropRequest.aspectRatio]).
///
/// Imagem mais larga que a faixa: corte centrado na horizontal. Mais alta:
/// [ReportBannerCropRequest.focusY] escolhe a altura do corte (0 = topo,
/// 1 = base), como `BoxFit.cover` com `Alignment(0, 2 * focusY - 1)`.
/// Reduz para no máximo [ReportBannerCropRequest.recommendedWidth] de
/// largura (nunca amplia) e grava JPEG. Devolve `null` se os bytes não são
/// imagem.
ReportBannerCrop? cropReportBanner(ReportBannerCropRequest request) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(request.bytes);
  } catch (_) {
    // Alguns decoders do pacote `image` lançam em vez de devolver null.
    return null;
  }
  if (decoded == null) return null;
  final source = img.bakeOrientation(decoded);
  if (source.width <= 0 || source.height <= 0) return null;

  final ratio = request.aspectRatio;
  final focus = request.focusY.clamp(0.0, 1.0);
  int cropW;
  int cropH;
  int x;
  int y;
  if (source.width / source.height >= ratio) {
    cropH = source.height;
    cropW = (cropH * ratio).round().clamp(1, source.width);
    x = (source.width - cropW) ~/ 2;
    y = 0;
  } else {
    cropW = source.width;
    cropH = (cropW / ratio).round().clamp(1, source.height);
    x = 0;
    y = ((source.height - cropH) * focus).round();
  }

  var band = img.copyCrop(source, x: x, y: y, width: cropW, height: cropH);
  if (band.width > request.recommendedWidth) {
    band = img.copyResize(
      band,
      width: request.recommendedWidth,
      height: (request.recommendedWidth / ratio).round(),
      interpolation: img.Interpolation.average,
    );
  }
  return ReportBannerCrop(
    jpeg: Uint8List.fromList(img.encodeJpg(band, quality: 86)),
    width: band.width,
    height: band.height,
    sourceCropWidth: cropW,
  );
}
